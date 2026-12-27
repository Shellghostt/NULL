import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'local_vault.dart';
import 'sync_transport.dart';
import 'vault_crypto.dart';

final class SyncChangePage {
  SyncChangePage(
    this.records, {
    required this.until,
    required this.cursor,
    required this.hasMore,
  });
  final List<SyncRecord> records;
  final int until, cursor;
  final bool hasMore;
}

final class SyncMutation {
  SyncMutation.accepted(this.revision, this.sequence)
    : current = null,
      accepted = true;
  SyncMutation.conflict(this.current)
    : revision = 0,
      sequence = 0,
      accepted = false;
  final bool accepted;
  final int revision, sequence;
  final SyncRecord? current;
}

abstract interface class SyncPeer {
  Future<SyncChangePage> pull(SyncState state);
  Future<SyncMutation> mutate(
    SyncFlight flight,
    Future<void> Function(int) checkpoint,
  );
  void close();
}

/// A run owns no plaintext records; storage serializes each atomic transition.
final class SyncEngine {
  SyncEngine(this.local, this.peer, {DateTime Function()? now})
    : _now = now ?? DateTime.now;
  final LocalVaultSession local;
  final SyncPeer peer;
  final DateTime Function() _now;
  final _changes = StreamController<void>.broadcast();
  Stream<void> get changes => _changes.stream;
  VaultSyncException? issue;
  bool _closed = false, _running = false, _halted = false;
  bool get running => _running;
  void _active() {
    if (_closed || !local.active)
      throw const VaultSyncException(SyncIssue.paused);
  }

  Future<void> _send(SyncFlight flight) async {
    _active();
    final result = await peer.mutate(
      flight,
      (next) => local.checkpointSyncFlight(flight.operationId, next),
    );
    _active();
    if (result.accepted) {
      await local.acceptSyncFlight(
        flight.operationId,
        revision: result.revision,
        sequence: result.sequence,
      );
    } else {
      await local.conflictSyncFlight(flight.operationId, result.current);
    }
    _changes.add(null);
  }

  Future<void> _pull() async {
    while (true) {
      _active();
      final state = (await local.syncState())!;
      final page = await peer.pull(state);
      _active();
      await local.stageSyncPage(
        page.records,
        until: page.until,
        cursor: page.cursor,
        hasMore: page.hasMore,
        binding: state.binding,
      );
      if (!page.hasMore) {
        await local.applySyncInbox(binding: state.binding);
        _changes.add(null);
        return;
      }
    }
  }

  Future<void> run() async {
    if (_running || _closed || _halted) return;
    _running = true;
    try {
      _active();
      final state = (await local.syncState())!;
      if (state.retryAt.isAfter(_now().toUtc())) return;
      issue = null;
      final uncertain = await local.currentSyncFlight();
      if (uncertain != null) await _send(uncertain);
      await _pull();
      var sent = false;
      for (var i = 0; i < 25; i++) {
        _active();
        final flight = await local.claimSyncFlight();
        if (flight == null) break;
        await _send(flight);
        sent = true;
      }
      if (sent) await _pull();
    } on VaultSyncException catch (error) {
      issue = error;
      _halted = {
        SyncIssue.authentication,
        SyncIssue.protocol,
        SyncIssue.changed,
      }.contains(error.issue);
      if (local.active && !_closed) {
        final state = await local.syncState();
        final seconds = error.issue == SyncIssue.quota
            ? 3600
            : min(3600, 15 * (1 << min(state?.retryCount ?? 0, 8)));
        await local.deferSync(
          error.retryAt ?? _now().toUtc().add(Duration(seconds: seconds)),
        );
      }
      if (error.issue == SyncIssue.authentication) peer.close();
    } catch (_) {
      issue = const VaultSyncException(SyncIssue.protocol);
      _halted = true;
    } finally {
      _running = false;
      if (!_closed) _changes.add(null);
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    peer.close();
    unawaited(_changes.close());
  }
}

int syncInteger(Object? value, {int minimum = 0}) {
  if (value is! int || value < minimum || value > 9007199254740991)
    throw const VaultSyncException(SyncIssue.protocol);
  return value;
}

String syncIdentifier(Object? value) {
  if (value is! String || !RegExp(r'^[A-Za-z0-9_-]{22,64}$').hasMatch(value))
    throw const VaultSyncException(SyncIssue.protocol);
  return value;
}

Map<String, dynamic> syncObject(Object? value) {
  if (value is! Map<String, dynamic>)
    throw const VaultSyncException(SyncIssue.protocol);
  return value;
}

/// The free-tier wire contract uses immutable history references for downloads.
final class HttpSyncPeer implements SyncPeer {
  HttpSyncPeer(this.client, this.session, this.local);
  final SyncClient client;
  final MemorySyncSession session;
  final LocalVaultSession local;
  Future<SyncReply> request(
    String method,
    String path, {
    Map<String, Object?>? payload,
  }) => client.request(
    method,
    path,
    payload: payload,
    authorization: session.authorization,
  );

  void _version(Map<String, dynamic> data, String generation) {
    if (data['version'] != 1 || data['generation'] != generation)
      throw const VaultSyncException(SyncIssue.changed);
  }

  Never _failure(Map<String, dynamic> data) {
    throw VaultSyncException(
      data['error'] == 'generation_changed' ||
              data['error'] == 'cursor_regression'
          ? SyncIssue.changed
          : SyncIssue.protocol,
    );
  }

  @override
  Future<SyncChangePage> pull(SyncState state) async {
    final reply = await request(
      'GET',
      '/v1/changes?generation=${state.generation}&after=${state.pullCursor}&limit=50${state.pullUntil == null ? '' : '&until=${state.pullUntil}'}',
    );
    if (reply.status != 200) _failure(reply.data);
    final data = reply.data;
    _version(data, state.generation);
    final until = syncInteger(data['until']),
        cursor = syncInteger(data['cursor']);
    if (until < state.pullCursor || cursor < state.pullCursor)
      throw const VaultSyncException(SyncIssue.changed);
    if (data['changes'] is! List ||
        (data['changes'] as List).length > 50 ||
        data['has_more'] is! bool)
      throw const VaultSyncException(SyncIssue.protocol);
    await local.beginSyncSnapshot(until, binding: state.binding);
    final records = <SyncRecord>[];
    var previous = state.pullCursor;
    for (final entry in data['changes'] as List) {
      final manifest = syncObject(entry);
      final sequence = syncInteger(manifest['sequence'], minimum: 1);
      if (sequence <= previous || sequence > until)
        throw const VaultSyncException(SyncIssue.protocol);
      previous = sequence;
      records.add(await _record(manifest, state));
    }
    return SyncChangePage(
      records,
      until: until,
      cursor: cursor,
      hasMore: data['has_more'] as bool,
    );
  }

  Future<SyncRecord> _record(Map<String, dynamic> data, SyncState state) async {
    final sequence = syncInteger(data['sequence'], minimum: 1),
        revision = syncInteger(data['revision'], minimum: 1);
    final record = Map<String, dynamic>.from(syncObject(data['record']));
    final id = syncIdentifier(record['recordId']);
    if ((data.containsKey('id') && data['id'] != id) ||
        record['vaultId'] != local.header.vaultId ||
        data['deleted'] is! bool)
      throw const VaultSyncException(SyncIssue.protocol);
    final parts = syncInteger(data['ciphertext_parts']),
        characters = syncInteger(data['ciphertext_chars'], minimum: 24);
    if (parts > 86 ||
        characters > 1398124 ||
        characters % 4 != 0 ||
        (parts > 0 && parts != (characters + 16383) ~/ 16384))
      throw const VaultSyncException(SyncIssue.protocol);
    // Validate all envelope metadata before issuing requests or retaining chunks.
    EncryptedRecord.decode(
      jsonEncode({
        ...record,
        if (parts > 0) 'ciphertext': base64Encode(Uint8List(16)),
      }),
    );
    final reference = sha256
        .convert(
          utf8.encode(
            jsonEncode([
              state.generation,
              sequence,
              revision,
              data['deleted'],
              record,
              parts,
              characters,
            ]),
          ),
        )
        .toString();
    final cached = await local.cachedSyncDownload(
      sequence,
      reference,
      binding: state.binding,
    );
    if (cached != null) return cached;
    if (parts > 0) {
      if (record.containsKey('ciphertext'))
        throw const VaultSyncException(SyncIssue.protocol);
      final chunks = <String>[];
      for (var index = 0; index < parts; index++) {
        var chunk = await local.cachedSyncChunk(
          sequence,
          index,
          reference,
          binding: state.binding,
        );
        if (chunk == null) {
          final reply = await request(
            'GET',
            '/v1/changes/$sequence/chunks/$index?generation=${state.generation}',
          );
          if (reply.status != 200) _failure(reply.data);
          final body = reply.data;
          _version(body, state.generation);
          if (body['sequence'] != sequence ||
              body['index'] != index ||
              body['parts'] != parts ||
              body['chunk'] is! String)
            throw const VaultSyncException(SyncIssue.protocol);
          chunk = body['chunk'] as String;
          if (chunk.length != min(16384, characters - index * 16384))
            throw const VaultSyncException(SyncIssue.protocol);
          await local.saveSyncChunk(
            sequence,
            index,
            reference,
            chunk,
            binding: state.binding,
          );
        }
        chunks.add(chunk);
      }
      record['ciphertext'] = chunks.join();
    }
    if (record['ciphertext'] is! String ||
        (record['ciphertext'] as String).length != characters)
      throw const VaultSyncException(SyncIssue.protocol);
    try {
      final result = SyncRecord(
        record: EncryptedRecord.decode(jsonEncode(record)),
        revision: revision,
        sequence: sequence,
        deleted: data['deleted'] as bool,
      );
      await local.saveSyncDownload(result, reference, binding: state.binding);
      return result;
    } catch (_) {
      await local.dropSyncDownload(sequence);
      throw const VaultSyncException(SyncIssue.protocol);
    }
  }

  @override
  Future<SyncMutation> mutate(
    SyncFlight flight,
    Future<void> Function(int) checkpoint,
  ) async {
    final record = syncObject(jsonDecode(flight.envelope));
    final ciphertext = record['ciphertext'] as String;
    final common = <String, Object?>{
      'version': 1,
      'generation': flight.generation,
      'operation_id': flight.operationId,
      'base_revision': flight.baseRevision,
      'deleted': flight.deleted,
    };
    SyncReply reply;
    if (base64Decode(ciphertext).length <= 12288) {
      reply = await request(
        'POST',
        '/v1/mutations',
        payload: {...common, 'record': record},
      );
    } else {
      final parts = <String>[
        for (var start = 0; start < ciphertext.length; start += 16384)
          ciphertext.substring(start, min(start + 16384, ciphertext.length)),
      ];
      if (flight.nextChunk > parts.length)
        throw const VaultSyncException(SyncIssue.protocol);
      for (var index = flight.nextChunk; index < parts.length; index++) {
        final staged = await request(
          'PUT',
          '/v1/uploads/${flight.operationId}/$index',
          payload: {
            'version': 1,
            'generation': flight.generation,
            'parts': parts.length,
            'chunk': parts[index],
          },
        );
        if (staged.status != 200 ||
            staged.data['version'] != 1 ||
            staged.data['status'] != 'staged')
          _failure(staged.data);
        await checkpoint(index + 1);
      }
      record.remove('ciphertext');
      reply = await request(
        'POST',
        '/v1/mutations/commit',
        payload: {
          ...common,
          'record': record,
          'chunks': [
            for (final part in parts)
              sha256.convert(ascii.encode(part)).toString(),
          ],
        },
      );
      if (reply.status == 409 && reply.data['error'] == 'upload_incomplete') {
        await local.resetSyncUpload(flight.operationId);
        throw const VaultSyncException(SyncIssue.offline);
      }
    }
    final data = reply.data;
    if (data['version'] != 1 || data['operation_id'] != flight.operationId)
      _failure(data);
    if (reply.status == 200 && data['status'] == 'accepted') {
      if (data['id'] != flight.recordId ||
          data['deleted'] != flight.deleted ||
          data['revision'] != flight.baseRevision + 1)
        throw const VaultSyncException(SyncIssue.protocol);
      return SyncMutation.accepted(
        syncInteger(data['revision'], minimum: 1),
        syncInteger(data['sequence'], minimum: 1),
      );
    }
    if (reply.status == 409 && data['status'] == 'conflict') {
      final current = data['current'] == null
          ? null
          : await _record(
              syncObject(data['current']),
              (await local.syncState())!,
            );
      if (current != null && current.id != flight.recordId)
        throw const VaultSyncException(SyncIssue.protocol);
      return SyncMutation.conflict(current);
    }
    _failure(data);
  }

  @override
  void close() {
    session.dispose();
    client.close();
  }
}
