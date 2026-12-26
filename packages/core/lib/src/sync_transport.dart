import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'local_vault.dart';

abstract interface class SyncWireClient {
  Future<SyncWireResponse> send(
    String method,
    Uri uri,
    Map<String, String> headers,
    Uint8List? body,
  );
  void close();
}

final class SyncWireResponse {
  SyncWireResponse({
    required this.status,
    required this.headers,
    required this.body,
    this.cancel,
  });
  final int status;
  final Map<String, String> headers;
  final Stream<List<int>> body;
  final void Function()? cancel;
}

final class IoSyncWireClient implements SyncWireClient {
  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..idleTimeout = const Duration(seconds: 15)
    ..userAgent = 'NULL/0.5';
  @override
  Future<SyncWireResponse> send(
    String method,
    Uri uri,
    Map<String, String> headers,
    Uint8List? body,
  ) async {
    final request = await _client.openUrl(method, uri);
    request.followRedirects = false;
    request.maxRedirects = 0;
    headers.forEach(request.headers.set);
    if (body != null) {
      request.contentLength = body.length;
      request.add(body);
    }
    final response = await request.close();
    final values = <String, String>{};
    response.headers.forEach(
      (name, items) => values[name.toLowerCase()] = items.join(','),
    );
    return SyncWireResponse(
      status: response.statusCode,
      headers: values,
      body: response,
      cancel: () => request.abort(),
    );
  }

  @override
  void close() => _client.close(force: true);
}

final class SyncReply {
  SyncReply(this.status, this.data);
  final int status;
  final Map<String, dynamic> data;
}

/// One serialized, paced HTTPS origin. No credential redirects or raw diagnostics.
final class SyncClient {
  SyncClient(
    Uri origin, {
    SyncWireClient? wire,
    DateTime Function()? now,
    Future<void> Function(Duration)? wait,
    bool Function()? isActive,
    int Function()? monotonicMilliseconds,
  }) : origin = validateSyncOrigin(origin),
       _wire = wire ?? IoSyncWireClient(),
       _now = now ?? _utcNow,
       _wait = wait ?? Future<void>.delayed,
       _isActive = isActive ?? _yes,
       _monotonic = monotonicMilliseconds;
  final Uri origin;
  final SyncWireClient _wire;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _wait;
  final bool Function() _isActive;
  final int Function()? _monotonic;
  int get _elapsed => _monotonic?.call() ?? _clock.elapsedMilliseconds;
  final Stopwatch _clock = Stopwatch()..start();
  Future<void> _tail = Future.value();
  int _nextStart = 0;
  bool _closed = false;
  static DateTime _utcNow() => DateTime.now().toUtc();
  static bool _yes() => true;
  void _active() {
    if (_closed || !_isActive())
      throw const VaultSyncException(SyncIssue.paused);
  }

  Future<SyncReply> request(
    String method,
    String path, {
    Map<String, Object?>? payload,
    String? authorization,
  }) {
    final operation = _tail.then(
      (_) => _request(method, path, payload, authorization),
    );
    _tail = operation.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return operation;
  }

  Future<SyncReply> _request(
    String method,
    String path,
    Map<String, Object?>? payload,
    String? authorization,
  ) async {
    Uint8List? encoded;
    try {
      _active();
      final relative = Uri.parse(path);
      if (!path.startsWith('/') ||
          path.startsWith('//') ||
          relative.hasScheme ||
          relative.hasAuthority)
        throw const VaultSyncException(SyncIssue.protocol);
      final target = origin.resolveUri(relative);
      if (target.origin != origin.origin)
        throw const VaultSyncException(SyncIssue.protocol);
      if (payload != null) {
        encoded = Uint8List.fromList(utf8.encode(jsonEncode(payload)));
        if (encoded.length > 32768)
          throw const VaultSyncException(SyncIssue.protocol);
      }
      final pause = _nextStart - _elapsed;
      if (pause > 0) await _wait(Duration(milliseconds: pause));
      _active();
      _nextStart = _elapsed + 1100;
      final response = await _wire
          .send(method, target, {
            'accept': 'application/json',
            'cache-control': 'no-store',
            if (payload != null) 'content-type': 'application/json',
            if (authorization != null) 'authorization': authorization,
          }, encoded)
          .timeout(const Duration(seconds: 30));
      _active();
      if (response.status == 401) {
        response.cancel?.call();
        throw const VaultSyncException(SyncIssue.authentication);
      }
      if (response.status == 429) {
        response.cancel?.call();
        final raw = response.headers['retry-after'];
        var seconds = int.tryParse(raw ?? '');
        if (seconds == null && raw != null) {
          try {
            seconds = HttpDate.parse(raw).difference(_now()).inSeconds;
          } catch (_) {}
        }
        throw VaultSyncException(
          SyncIssue.rateLimited,
          retryAt: _now().add(
            Duration(seconds: (seconds ?? 60).clamp(1, 86400)),
          ),
        );
      }
      if (response.status == 507) {
        response.cancel?.call();
        throw const VaultSyncException(SyncIssue.quota);
      }
      if (response.status >= 500) {
        response.cancel?.call();
        throw const VaultSyncException(SyncIssue.offline);
      }
      if (response.status >= 300 && response.status < 400) {
        response.cancel?.call();
        throw const VaultSyncException(SyncIssue.protocol);
      }
      if (response.headers['content-type']
                  ?.split(';')
                  .first
                  .trim()
                  .toLowerCase() !=
              'application/json' ||
          response.headers['cache-control']?.contains('no-store') != true) {
        response.cancel?.call();
        throw const VaultSyncException(SyncIssue.protocol);
      }
      final data = BytesBuilder(copy: false);
      var size = 0;
      await for (final chunk in response.body.timeout(
        const Duration(seconds: 30),
      )) {
        _active();
        size += chunk.length;
        if (size > 32768) {
          response.cancel?.call();
          throw const VaultSyncException(SyncIssue.protocol);
        }
        data.add(chunk);
      }
      _active();
      final bytes = data.takeBytes();
      dynamic value;
      try {
        value = jsonDecode(utf8.decode(bytes));
      } finally {
        bytes.fillRange(0, bytes.length, 0);
      }
      if (value is! Map<String, dynamic>)
        throw const VaultSyncException(SyncIssue.protocol);
      if (![200, 201, 409].contains(response.status))
        throw const VaultSyncException(SyncIssue.protocol);
      return SyncReply(response.status, value);
    } on VaultSyncException {
      rethrow;
    } on FormatException {
      throw const VaultSyncException(SyncIssue.protocol);
    } catch (_) {
      throw VaultSyncException(_closed ? SyncIssue.paused : SyncIssue.offline);
    } finally {
      encoded?.fillRange(0, encoded.length, 0);
    }
  }

  void close() {
    _closed = true;
    _wire.close();
  }
}

/// Intentionally has no persistence interface. Immutable VM strings cannot be
/// guaranteed erased; owned token bytes are cleared and references dropped.
final class MemorySyncSession {
  MemorySyncSession({
    required String token,
    required this.expiresAt,
    required this.generation,
  }) : _bytes = Uint8List.fromList(ascii.encode(token)) {
    try {
      final decoded = base64Url.decode(base64Url.normalize(token));
      try {
        if (token.length != 43 ||
            decoded.length != 32 ||
            base64Url.encode(decoded).replaceAll('=', '') != token)
          throw const VaultSyncException(SyncIssue.protocol);
      } finally {
        decoded.fillRange(0, decoded.length, 0);
      }
      final remaining = expiresAt.toUtc().difference(DateTime.now().toUtc());
      if (remaining.isNegative ||
          remaining > const Duration(days: 30, minutes: 1))
        throw const VaultSyncException(SyncIssue.protocol);
    } catch (_) {
      dispose();
      throw const VaultSyncException(SyncIssue.protocol);
    }
  }
  final Uint8List _bytes;
  final DateTime expiresAt;
  final String generation;
  bool _disposed = false;
  String get authorization {
    if (_disposed || !DateTime.now().toUtc().isBefore(expiresAt))
      throw const VaultSyncException(SyncIssue.authentication);
    return 'Bearer ${ascii.decode(_bytes)}';
  }

  void dispose() {
    _disposed = true;
    _bytes.fillRange(0, _bytes.length, 0);
  }

  @override
  String toString() => 'Memory-only sync session.';
}
