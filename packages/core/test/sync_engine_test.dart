import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:null_core/null_core.dart';
import 'package:test/test.dart';

Uint8List bytes(String text) => Uint8List.fromList(utf8.encode(text));

class Peer implements SyncPeer {
  final records = <String, SyncRecord>{},
      history = <SyncRecord>[],
      receipts = <String, SyncMutation>{};
  bool loseNext = false;
  int sequence = 0;
  @override
  Future<SyncChangePage> pull(SyncState state) async {
    final until = state.pullUntil ?? sequence,
        values = history
            .where((v) => v.sequence > state.pullCursor && v.sequence <= until)
            .take(50)
            .toList();
    final cursor = values.isEmpty ? state.pullCursor : values.last.sequence;
    return SyncChangePage(
      values,
      until: until,
      cursor: cursor,
      hasMore: cursor < until,
    );
  }

  @override
  Future<SyncMutation> mutate(
    SyncFlight flight,
    Future<void> Function(int) checkpoint,
  ) async {
    final cached = receipts[flight.operationId];
    if (cached != null) return cached;
    final old = records[flight.recordId];
    late SyncMutation result;
    if ((old == null && flight.baseRevision == 0) ||
        (old != null && !old.deleted && old.revision == flight.baseRevision)) {
      final value = SyncRecord(
        record: EncryptedRecord.decode(flight.envelope),
        revision: flight.baseRevision + 1,
        sequence: ++sequence,
        deleted: flight.deleted,
      );
      records[value.id] = value;
      history.add(value);
      result = SyncMutation.accepted(value.revision, value.sequence);
    } else {
      result = SyncMutation.conflict(old);
    }
    receipts[flight.operationId] = result;
    if (loseNext) {
      loseNext = false;
      throw const VaultSyncException(SyncIssue.offline);
    }
    return result;
  }

  @override
  void close() {}
}

void main() {
  test('two offline devices converge without losing either edit; conflict markers replicate', () async {
    final dir = await Directory.systemTemp.createTemp('null-two-device-');
    final a = await LocalVault.open(File('${dir.path}/a.sqlite')),
        b = await LocalVault.open(File('${dir.path}/b.sqlite'));
    final created = await (await VaultCrypto.initialize()).createVault(
      'VVVVVVVVVVVVVVVVVVVVVV',
      bytes('NULL synthetic sync master'),
    );
    try {
      await a.initialize(created.header);
      await b.initialize(created.header);
      final sa = await a.unlock(bytes('NULL synthetic sync master')),
          sb = await b.unlock(bytes('NULL synthetic sync master'));
      for (final s in [sa, sb]) {
        await s.configureSync(Uri.parse('https://sync.null.example'));
        await s.observeSyncServer('AAAAAAAAAAAAAAAAAAAAAA', 1, 1);
      }
      final peer = Peer(), ea = SyncEngine(sa, peer), eb = SyncEngine(sb, peer);
      final id = sa.newRecordId();
      await sa.put(
        VaultItem(
          id: id,
          type: 'note',
          title: 'Shared fixture',
          fields: {'note': 'Base'},
        ),
      );
      await ea.run();
      await eb.run();
      await sa.put(
        sa.items.single.copyWith(fields: {'note': 'Device A offline'}),
      );
      await sb.put(
        sb.items.single.copyWith(fields: {'note': 'Device B offline'}),
      );
      await ea.run();
      await eb.run();
      await ea.run();
      expect(sa.items.map((v) => v.fields['note']).toSet(), {
        'Device A offline',
        'Device B offline',
      });
      expect(sb.items.length, 2);
      expect((await sa.syncConflicts()).length, 1);
      expect((await sb.syncConflicts()).length, 1);
      await sb.resolveSyncConflict(
        (await sb.syncConflicts()).single.id,
        SyncResolution.keepBoth,
      );
      await eb.run();
      await ea.run();
      expect(await sa.syncConflicts(), isEmpty);
    } finally {
      await a.close();
      await b.close();
      created.unlocked.dispose();
      created.recoveryKey.dispose();
      await dir.delete(recursive: true);
    }
  });
  test(
    'lost acknowledgement retries the exact operation after new local edits',
    () async {
      final dir = await Directory.systemTemp.createTemp('null-sync-loss-');
      final store = await LocalVault.open(File('${dir.path}/vault.sqlite'));
      final created = await (await VaultCrypto.initialize()).createVault(
        'VVVVVVVVVVVVVVVVVVVVVV',
        bytes('NULL synthetic sync master'),
      );
      try {
        await store.initialize(created.header);
        final local = await store.unlock(bytes('NULL synthetic sync master'));
        await local.configureSync(Uri.parse('https://sync.null.example'));
        await local.observeSyncServer('AAAAAAAAAAAAAAAAAAAAAA', 1, 1);
        var clock = DateTime.now().toUtc();
        final peer = Peer(), engine = SyncEngine(local, peer, now: () => clock);
        final id = local.newRecordId();
        await local.put(
          VaultItem(
            id: id,
            type: 'note',
            title: 'Fixture',
            fields: {'note': 'First edit'},
          ),
        );
        peer.loseNext = true;
        await engine.run();
        expect((await store.pendingChanges()).length, 1);
        final flight = (await local.currentSyncFlight())!;
        await local.put(
          local.items.single.copyWith(
            fields: {'note': 'Edit during uncertain request'},
          ),
        );
        clock = clock.add(const Duration(minutes: 1));
        await engine.run();
        expect(peer.receipts.containsKey(flight.operationId), isTrue);
        expect(peer.records[id]!.revision, 2);
        expect(await store.pendingChanges(), isEmpty);
        expect(
          local.items.single.fields['note'],
          'Edit during uncertain request',
        );
      } finally {
        await store.close();
        created.unlocked.dispose();
        created.recoveryKey.dispose();
        await dir.delete(recursive: true);
      }
    },
  );
}
