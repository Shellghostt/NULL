import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:null_core/null_core.dart';
import 'package:test/test.dart';
import 'package:null_core/src/local_vault_database.dart';

import 'sync_engine_test.dart' show Peer;
import 'sync_transport_test.dart' show Wire, reply;

Uint8List bytes(String value) => Uint8List.fromList(utf8.encode(value));
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases =
      true; // Separate file executors.
  late Directory dir;
  late LocalVault store;
  late LocalVaultDatabase database;
  late CreatedVault created;
  late LocalVaultSession local;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('null-resilience-');
    database = LocalVaultDatabase.forFile(File('${dir.path}/a.sqlite'));
    store = await LocalVault.openDatabase(database);
    created = await (await VaultCrypto.initialize()).createVault(
      'VVVVVVVVVVVVVVVVVVVVVV',
      bytes('NULL synthetic sync master'),
    );
    await store.initialize(created.header);
    local = await store.unlock(bytes('NULL synthetic sync master'));
    await local.configureSync(Uri.parse('https://sync.null.example'));
    await local.observeSyncServer('GGGGGGGGGGGGGGGGGGGGGG', 1, 1);
  });
  tearDown(() async {
    await store.close();
    created.unlocked.dispose();
    created.recoveryKey.dispose();
    await dir.delete(recursive: true);
  });
  test(
    'large encrypted download resumes from its saved chunk after restart',
    () async {
      final id = local.newRecordId(),
          item = VaultItem(
            id: local.newRecordId(),
            type: 'note',
            title: 'Synthetic large fixture',
            fields: {'note': 'x' * 40000},
          );
      final plain = item.encodePayload();
      late EncryptedRecord envelope;
      try {
        envelope = created.unlocked.sealRecord(id, 'note', plain);
      } finally {
        plain.fillRange(0, plain.length, 0);
      }
      final map = jsonDecode(envelope.encode()) as Map<String, dynamic>,
          cipher = map.remove('ciphertext') as String,
          parts = (cipher.length + 16383) ~/ 16384;
      final manifest = {
        'sequence': 1,
        'id': id,
        'revision': 1,
        'deleted': false,
        'record': map,
        'ciphertext_parts': parts,
        'ciphertext_chars': cipher.length,
      };
      Map<String, Object> page() => {
        'version': 1,
        'generation': 'GGGGGGGGGGGGGGGGGGGGGG',
        'until': 1,
        'cursor': 1,
        'has_more': false,
        'changes': [manifest],
      };
      final wire = Wire()
        ..replies.add(reply(200, page()))
        ..replies.add(
          reply(200, {
            'version': 1,
            'generation': 'GGGGGGGGGGGGGGGGGGGGGG',
            'sequence': 1,
            'index': 0,
            'parts': parts,
            'chunk': cipher.substring(0, 16384),
          }),
        )
        ..replies.add(reply(503, {}));
      MemorySyncSession token() => MemorySyncSession(
        token: base64UrlEncode(List.filled(32, 7)).replaceAll('=', ''),
        expiresAt: DateTime.now().add(const Duration(days: 1)),
        generation: 'GGGGGGGGGGGGGGGGGGGGGG',
      );
      final peer = HttpSyncPeer(
        SyncClient(
          Uri.parse('https://sync.null.example'),
          wire: wire,
          wait: (_) async {},
        ),
        token(),
        local,
      );
      await expectLater(
        peer.pull((await local.syncState())!),
        throwsA(isA<VaultSyncException>()),
      );
      peer.close();
      expect((await local.syncState())!.cursor, 0);
      await store.close();
      store = await LocalVault.open(File('${dir.path}/a.sqlite'));
      local = await store.unlock(bytes('NULL synthetic sync master'));
      final resumed = Wire()..replies.add(reply(200, page()));
      for (var index = 1; index < parts; index++) {
        resumed.replies.add(
          reply(200, {
            'version': 1,
            'generation': 'GGGGGGGGGGGGGGGGGGGGGG',
            'sequence': 1,
            'index': index,
            'parts': parts,
            'chunk': cipher.substring(
              index * 16384,
              (index + 1) * 16384 > cipher.length
                  ? cipher.length
                  : (index + 1) * 16384,
            ),
          }),
        );
      }
      final next = HttpSyncPeer(
        SyncClient(
          Uri.parse('https://sync.null.example'),
          wire: resumed,
          wait: (_) async {},
        ),
        token(),
        local,
      );
      final result = await next.pull((await local.syncState())!);
      expect(
        resumed.calls.any((uri) => uri.path.endsWith('/chunks/0')),
        isFalse,
      );
      await local.stageSyncPage(
        result.records,
        until: result.until,
        cursor: result.cursor,
        hasMore: result.hasMore,
      );
      await local.applySyncInbox();
      expect(local.items.single.fields['note']!.length, 40000);
      next.close();
    },
  );
  test('remote folder deletion and cycle repair retain children and require review', () async {
    final peer = Peer(), engine = SyncEngine(local, peer);
    await engine.run();
    final parent = local.newRecordId(), child = local.newRecordId();
    await local.put(VaultItem(id: parent, type: 'folder', title: 'Parent'));
    await local.put(
      VaultItem(id: child, type: 'note', title: 'Child', folderId: parent),
    );
    await engine.run();
    final remote = peer.records[parent]!,
        deleted = SyncRecord(
          record: remote.record,
          revision: remote.revision + 1,
          sequence: ++peer.sequence,
          deleted: true,
        );
    peer.records[parent] = deleted;
    peer.history.add(deleted);
    await engine.run();
    expect(local.items.single.folderId, isNull);
    expect((await local.syncConflicts()).single.kind, 'folderRepair');
  });
  test('credential intent is encrypted and an accepted header update preserves pending edits', () async {
    final candidate = await (await VaultCrypto.initialize()).unlock(
      created.header,
      bytes('NULL synthetic sync master'),
    );
    await candidate.changePassword(
      candidate.header,
      bytes('NULL synthetic updated master'),
    );
    final op = local.newRecordId(), id = local.newRecordId();
    await local.put(
      VaultItem(
        id: id,
        type: 'note',
        title: 'Pending offline item',
        fields: {'note': 'Preserved'},
      ),
    );
    await local.saveSyncCredentialIntent(op, {
      'canary': 'SYNTHETIC_INTENT_NOT_PLAINTEXT',
      'operation_id': op,
    });
    await local.completeSyncCredentials(candidate, op, 2, 2);
    expect(await local.syncCredentialIntent(), isNull);
    expect((await store.pendingChanges()).length, 1);
    expect((await local.syncState())!.credentialGeneration, 2);
    store.lock();
    local = await store.unlock(bytes('NULL synthetic updated master'));
    expect(local.items.single.fields['note'], 'Preserved');
    await store.close();
    expect(
      utf8.decode(
        await File('${dir.path}/a.sqlite').readAsBytes(),
        allowMalformed: true,
      ),
      isNot(contains('SYNTHETIC_INTENT_NOT_PLAINTEXT')),
    );
  });
  test('schema one migration retains encrypted records and exact pending operations', () async {
    await local.put(
      VaultItem(
        id: local.newRecordId(),
        type: 'note',
        title: 'Synthetic migrated item',
        fields: {'note': 'Migration canary'},
      ),
    );
    final before = (await store.pendingChanges()).single;
    for (final table in [
      'local_sync_device',
      'local_sync_state',
      'local_sync_shadow',
      'local_sync_flight',
      'local_sync_inbox',
      'local_sync_downloads',
      'local_sync_chunks',
      'local_sync_intent',
    ]) {
      await database.customStatement('DROP TABLE $table');
    }
    await database.customStatement('PRAGMA user_version=1');
    await store.close();
    store = await LocalVault.open(File('${dir.path}/a.sqlite'));
    local = await store.unlock(bytes('NULL synthetic sync master'));
    expect(local.items.single.fields['note'], 'Migration canary');
    final after = (await store.pendingChanges()).single;
    expect(after.operationId, before.operationId);
    expect(after.envelope, before.envelope);
    expect(await local.syncState(), isNull);
  });
  test(
    'failed cursor commit rolls back applied records and preserves the inbox',
    () async {
      final id = local.newRecordId();
      final plain = VaultItem(
        id: id,
        type: 'note',
        title: 'Synthetic atomic page',
      ).encodePayload();
      final record = created.unlocked.sealRecord(id, 'note', plain);
      plain.fillRange(0, plain.length, 0);
      await local.stageSyncPage(
        [SyncRecord(record: record, revision: 1, sequence: 1, deleted: false)],
        until: 1,
        cursor: 1,
        hasMore: false,
      );
      await database.customStatement(
        "CREATE TRIGGER fail_sync_cursor BEFORE UPDATE OF cursor ON local_sync_state BEGIN SELECT RAISE(ABORT,'synthetic interrupted cursor'); END",
      );
      await expectLater(
        local.applySyncInbox(),
        throwsA(isA<VaultStorageException>()),
      );
      expect(local.items, isEmpty);
      expect((await local.syncState())!.cursor, 0);
      await database.customStatement('DROP TRIGGER fail_sync_cursor');
      await local.applySyncInbox();
      expect(local.items.single.id, id);
      expect((await local.syncState())!.cursor, 1);
    },
  );
  test('conflict at maximum title length preserves the exact title and encrypted review', () async {
    final peer = Peer(), engine = SyncEngine(local, peer);
    final id = local.newRecordId();
    await local.put(
      VaultItem(
        id: id,
        type: 'note',
        title: 'T' * 256,
        fields: {'note': 'Local'},
      ),
    );
    await engine.run();
    await local.put(local.items.single.copyWith(fields: {'note': 'Offline'}));
    final payload = local.items.single
        .copyWith(fields: {'note': 'Remote'})
        .encodePayload();
    final incoming = created.unlocked.sealRecord(id, 'note', payload);
    payload.fillRange(0, payload.length, 0);
    peer.records[id] = SyncRecord(
      record: incoming,
      revision: 2,
      sequence: ++peer.sequence,
      deleted: false,
    );
    peer.history.add(peer.records[id]!);
    await engine.run();
    expect(local.items.length, 2);
    expect(local.items.every((item) => item.title == 'T' * 256), isTrue);
    expect((await local.syncConflicts()).length, 1);
  });
}
