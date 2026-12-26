import 'dart:convert';
import 'dart:typed_data';

import 'package:null_core/null_core.dart';
import 'package:test/test.dart';

class Wire implements SyncWireClient {
  final calls = <Uri>[];
  final replies = <SyncWireResponse>[];
  @override
  Future<SyncWireResponse> send(
    String method,
    Uri uri,
    Map<String, String> headers,
    Uint8List? body,
  ) async {
    calls.add(uri);
    return replies.removeAt(0);
  }

  @override
  void close() {}
}

SyncWireResponse reply(
  int status,
  Object value, {
  Map<String, String> headers = const {},
}) => SyncWireResponse(
  status: status,
  headers: {
    'content-type': 'application/json',
    'cache-control': 'no-store',
    ...headers,
  },
  body: Stream.value(utf8.encode(jsonEncode(value))),
);
void main() {
  test(
    'exact HTTPS origins only; redirects cannot receive credentials',
    () async {
      final wire = Wire()
        ..replies.add(
          SyncWireResponse(
            status: 302,
            headers: {'location': 'https://untrusted.example/'},
            body: const Stream.empty(),
          ),
        );
      for (final url in [
        'http://sync.null.example',
        'https://user:synthetic@sync.null.example',
        'https://sync.null.example/path',
        'https://sync.null.example/?secret=x',
      ]) {
        expect(
          () => SyncClient(Uri.parse(url), wire: wire),
          throwsA(isA<VaultSyncException>()),
        );
      }
      final client = SyncClient(
        Uri.parse('https://sync.null.example'),
        wire: wire,
      );
      await expectLater(
        client.request(
          'POST',
          '/v1/sessions',
          authorization: 'Basic synthetic',
        ),
        throwsA(isA<VaultSyncException>()),
      );
      expect(wire.calls.length, 1);
      client.close();
    },
  );
  test('response byte cap is enforced before JSON decoding', () async {
    final wire = Wire()
      ..replies.add(
        SyncWireResponse(
          status: 200,
          headers: {
            'content-type': 'application/json',
            'cache-control': 'no-store',
          },
          body: Stream.value(List.filled(32769, 65)),
        ),
      );
    final client = SyncClient(
      Uri.parse('https://sync.null.example'),
      wire: wire,
    );
    await expectLater(
      client.request('GET', '/v1/devices'),
      throwsA(isA<VaultSyncException>()),
    );
    client.close();
  });
  test(
    'requests are serialized and paced; Retry-After becomes a cooldown',
    () async {
      var time = DateTime.utc(2026, 1, 1);
      var elapsed = 0;
      final waits = <Duration>[];
      final wire = Wire()
        ..replies.addAll([
          reply(200, {'version': 1}),
          reply(
            429,
            {'error': 'private-body-canary'},
            headers: {'retry-after': '120'},
          ),
        ]);
      final client = SyncClient(
        Uri.parse('https://sync.null.example'),
        wire: wire,
        now: () => time,
        monotonicMilliseconds: () => elapsed,
        wait: (d) async {
          waits.add(d);
          time = time.add(d);
          elapsed += d.inMilliseconds;
        },
      );
      await client.request('GET', '/v1/devices');
      try {
        await client.request('GET', '/v1/devices');
        fail('Expected quota');
      } on VaultSyncException catch (e) {
        expect(e.issue, SyncIssue.rateLimited);
        expect(e.retryAt!.difference(time).inSeconds, 120);
        expect(e.toString(), isNot(contains('private-body-canary')));
      }
      expect(waits.single.inMilliseconds, greaterThanOrEqualTo(1100));
      client.close();
    },
  );
  test('memory token is unusable after disposal', () {
    final token = MemorySyncSession(
      token: base64UrlEncode(List.filled(32, 7)).replaceAll('=', ''),
      expiresAt: DateTime.now().toUtc().add(const Duration(days: 1)),
      generation: 'AAAAAAAAAAAAAAAAAAAAAA',
    );
    expect(token.authorization, startsWith('Bearer '));
    expect(token.toString(), isNot(contains('BwcH')));
    token.dispose();
    expect(() => token.authorization, throwsA(isA<VaultSyncException>()));
  });
}
