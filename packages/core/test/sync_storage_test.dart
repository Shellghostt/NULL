import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:null_core/null_core.dart';
import 'package:test/test.dart';

Uint8List bytes(String v) => Uint8List.fromList(utf8.encode(v));
const master = 'NULL public synthetic sync password';
const generation = 'AAAAAAAAAAAAAAAAAAAAAA';
void main() {
  late Directory dir;
  late LocalVault store;
  late LocalVaultSession session;
  late CreatedVault created;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('null-sync-storage-');
    store = await LocalVault.open(File('${dir.path}/vault.sqlite'));
    created = await (await VaultCrypto.initialize()).createVault(
      'VVVVVVVVVVVVVVVVVVVVVV',
      bytes(master),
    );
    await store.initialize(created.header);
    session = await store.unlock(bytes(master));
    await session.configureSync(Uri.parse('https://sync.null.example'));
    await session.observeSyncServer(generation, 1, 1);
    await session.stageSyncPage([], until: 0, cursor: 0, hasMore: false);
    await session.applySyncInbox();
  });
  tearDown(() async {
    await store.close();
    created.unlocked.dispose();
    created.recoveryKey.dispose();
    await dir.delete(recursive: true);
  });
  VaultItem item(
    String id,
    String title, {
    String? folder,
    String type = 'note',
  }) => VaultItem(
    id: id,
    type: type,
    title: title,
    folderId: folder,
    fields: type == 'folder' ? {} : {'note': 'Public synthetic payload'},
  );
  test(
    'acknowledgement preserves edits queued during an in-flight request',
    () async {
      final id = session.newRecordId();
      await session.put(item(id, 'Before send'));
      final flight = (await session.claimSyncFlight())!;
      await session.put(item(id, 'Edited while sending'));
      await session.acceptSyncFlight(
        flight.operationId,
        revision: 1,
        sequence: 1,
      );
      expect(session.items.single.title, 'Edited while sending');
      expect((await store.pendingChanges()).length, 1);
      expect((await session.claimSyncFlight())!.baseRevision, 1);
    },
  );
  test(
    'uncertain operation and chunk checkpoint survive close/reopen unchanged',
    () async {
      await session.put(item(session.newRecordId(), 'Restart fixture'));
      final first = (await session.claimSyncFlight())!;
      await session.checkpointSyncFlight(first.operationId, 1);
      await store.close();
      store = await LocalVault.open(File('${dir.path}/vault.sqlite'));
      session = await store.unlock(bytes(master));
      final again = (await session.claimSyncFlight())!;
      expect(again.operationId, first.operationId);
      expect(again.envelope, first.envelope);
      expect(again.baseRevision, first.baseRevision);
      expect(again.nextChunk, 1);
    },
  );
  test(
    'conflict copy uses a fresh authenticated ID and retry cannot duplicate it',
    () async {
      final id = session.newRecordId();
      await session.put(item(id, 'My offline edit'));
      final flight = (await session.claimSyncFlight())!;
      final remoteItem = item(id, 'Other device edit');
      final plaintext = remoteItem.encodePayload();
      final remote = SyncRecord(
        record: created.unlocked.sealRecord(id, 'note', plaintext),
        revision: 1,
        sequence: 1,
        deleted: false,
      );
      plaintext.fillRange(0, plaintext.length, 0);
      await session.conflictSyncFlight(flight.operationId, remote);
      await session.conflictSyncFlight(flight.operationId, remote);
      expect(session.items.length, 2);
      expect((await session.syncConflicts()).length, 1);
      final copy = session.items.singleWhere((v) => v.id != id);
      expect(copy.title, contains('My offline edit'));
      expect((await store.pendingChanges()).single.recordId, copy.id);
      final encrypted = EncryptedRecord.decode(
        (await store.pendingChanges()).single.envelope,
      );
      expect(
        () => created.unlocked.openRecord(encrypted, id, 'note'),
        throwsA(isA<VaultCryptoException>()),
      );
    },
  );
  test(
    'tampered page cannot advance a durable cursor or overwrite local data',
    () async {
      final id = session.newRecordId();
      await session.put(item(id, 'Retained locally'));
      final flight = (await session.claimSyncFlight())!;
      final json = jsonDecode(flight.envelope) as Map<String, dynamic>;
      final cipher = base64Decode(json['ciphertext'] as String);
      cipher[0] ^= 1;
      json['ciphertext'] = base64Encode(cipher);
      final bad = SyncRecord(
        record: EncryptedRecord.decode(jsonEncode(json)),
        revision: 1,
        sequence: 1,
        deleted: false,
      );
      await expectLater(
        session.stageSyncPage([bad], until: 1, cursor: 1, hasMore: false),
        throwsA(isA<VaultCryptoException>()),
      );
      expect((await session.syncState())!.cursor, 0);
      expect(session.items.single.title, 'Retained locally');
      expect((await store.pendingChanges()).length, 1);
    },
  );
  test(
    'server-generation change keeps pending edits and accepted local records',
    () async {
      final id = session.newRecordId();
      await session.put(item(id, 'Accepted before restore'));
      final flight = (await session.claimSyncFlight())!;
      await session.acceptSyncFlight(
        flight.operationId,
        revision: 1,
        sequence: 1,
      );
      await session.observeSyncServer('BBBBBBBBBBBBBBBBBBBBBB', 1, 1);
      await session.stageSyncPage([], until: 0, cursor: 0, hasMore: false);
      await session.applySyncInbox();
      expect(session.items.single.title, 'Accepted before restore');
      expect((await store.pendingChanges()).length, 1);
      expect((await session.claimSyncFlight())!.baseRevision, 0);
    },
  );
  test('download checkpoint survives restart; applied cursor waits for full snapshot', () async {
    final id = session.newRecordId();
    final plain = item(id, 'Remote item').encodePayload();
    final remote = SyncRecord(
      record: created.unlocked.sealRecord(id, 'note', plain),
      revision: 1,
      sequence: 1,
      deleted: false,
    );
    plain.fillRange(0, plain.length, 0);
    await session.stageSyncPage([remote], until: 2, cursor: 1, hasMore: true);
    expect((await session.syncState())!.cursor, 0);
    await store.close();
    store = await LocalVault.open(File('${dir.path}/vault.sqlite'));
    session = await store.unlock(bytes(master));
    expect((await session.syncState())!.pullCursor, 1);
    await expectLater(
      session.stageSyncPage([], until: 2, cursor: 1, hasMore: true),
      throwsA(isA<VaultSyncException>()),
    );
    final id2 = session.newRecordId();
    final p = item(id2, 'Second remote item').encodePayload();
    await session.stageSyncPage(
      [
        SyncRecord(
          record: created.unlocked.sealRecord(id2, 'note', p),
          revision: 1,
          sequence: 2,
          deleted: false,
        ),
      ],
      until: 2,
      cursor: 2,
      hasMore: false,
    );
    p.fillRange(0, p.length, 0);
    await session.applySyncInbox();
    expect((await session.syncState())!.cursor, 2);
    expect(session.items.length, 2);
  });
}
