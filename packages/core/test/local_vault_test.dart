import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:null_core/null_core.dart';
import 'package:null_core/src/local_vault_database.dart';
import 'package:test/test.dart';

Uint8List _bytes(String value) => Uint8List.fromList(utf8.encode(value));
VaultItem _item(
  String id, {
  String type = 'login',
  String? folder,
  String title = 'Synthetic mail',
  bool favourite = false,
  List<String> tags = const [],
}) => VaultItem(
  id: id,
  type: type,
  title: title,
  folderId: folder,
  fields: type == 'folder'
      ? {}
      : {
          'username': 'demo@null.example',
          'password': 'synthetic-secret-canary-815',
          'website': 'https://mail.null.example',
        },
  favourite: favourite,
  tags: tags,
);

void main() {
  late Directory directory;
  late File file;
  late LocalVault store;
  late LocalVaultDatabase database;
  late CreatedVault prepared;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('null-local-vault-');
    file = File('${directory.path}/vault.sqlite');
    database = LocalVaultDatabase.forFile(file);
    store = await LocalVault.openDatabase(database);
    prepared = await (await VaultCrypto.initialize()).createVault(
      'synthetic-vault',
      _bytes('synthetic-master'),
    );
    await store.initialize(prepared.header);
  });
  tearDown(() async {
    await store.close();
    prepared.unlocked.dispose();
    prepared.recoveryKey.dispose();
    await directory.delete(recursive: true);
  });

  test(
    'a stale second window is locked before it can overwrite newer edits',
    () async {
      final first = await store.unlock(_bytes('synthetic-master'));
      final other = await LocalVault.open(file);
      try {
        final stale = await other.unlock(_bytes('synthetic-master'));
        await first.put(_item('one', title: 'Saved in the first window'));
        await expectLater(
          stale.put(_item('two')),
          throwsA(isA<VaultChangedException>()),
        );
        expect(other.isLocked, isTrue);
        final refreshed = await other.unlock(_bytes('synthetic-master'));
        expect(refreshed.items.single.title, 'Saved in the first window');
        expect((await other.pendingChanges()).length, 1);
      } finally {
        await other.close();
      }
    },
  );

  test(
    'queued edits survive and tombstoned identifiers cannot be reused',
    () async {
      final session = await store.unlock(_bytes('synthetic-master'));
      await Future.wait([session.put(_item('one')), session.put(_item('two'))]);
      expect(session.items.length, 2);
      expect((await store.pendingChanges()).length, 2);
      await session.remove('one');
      await expectLater(
        session.put(_item('one', type: 'note')),
        throwsA(isA<VaultDataException>()),
      );
      expect(session.items.single.id, 'two');
    },
  );

  test(
    'an authenticated but unknown payload version never publishes plaintext',
    () async {
      final payload = _bytes(
        jsonEncode({
          'v': 2,
          'title': 'Synthetic unsupported payload',
          'fields': <String, String>{},
          'folderId': null,
          'tags': <String>[],
          'favourite': false,
        }),
      );
      final record = prepared.unlocked.sealRecord(
        'unsupported',
        'note',
        payload,
      );
      await database
          .into(database.localVaultRecords)
          .insert(
            LocalVaultRecordsCompanion.insert(
              id: 'unsupported',
              envelope: record.encode(),
              revision: 1,
            ),
          );
      await expectLater(
        store.unlock(_bytes('synthetic-master')),
        throwsA(isA<VaultDataException>()),
      );
      expect(store.isLocked, isTrue);
    },
  );

  test('encrypted CRUD and pending operations survive restart', () async {
    final session = await store.unlock(_bytes('synthetic-master'));
    await session.put(
      _item(
        'one',
        title: 'Synthetic title canary 815',
        tags: ['work'],
        favourite: true,
      ),
    );
    expect(session.items.single.favourite, isTrue);
    expect((await store.pendingChanges()).single.revision, 1);
    await session.put(
      _item('one', title: 'Changed synthetic title', tags: ['work']),
    );
    expect((await store.pendingChanges()).last.revision, 2);
    await store.close();
    store = await LocalVault.open(file);
    expect(store.isLocked, isTrue);
    final reopened = await store.unlock(_bytes('synthetic-master'));
    expect(reopened.items.single.title, 'Changed synthetic title');
    expect((await store.pendingChanges()).length, 2);
    await reopened.remove('one');
    expect(reopened.items, isEmpty);
    expect((await store.pendingChanges()).last.deleted, isTrue);
  });

  test(
    'SQLite, WAL and pending changes never contain plaintext metadata/secrets',
    () async {
      final session = await store.unlock(_bytes('synthetic-master'));
      await session.put(
        _item(
          'one',
          title: 'Synthetic title canary 815',
          tags: ['synthetic-tag-canary'],
        ),
      );
      for (final entry in directory.listSync().whereType<File>()) {
        final contents = utf8.decode(
          await entry.readAsBytes(),
          allowMalformed: true,
        );
        for (final canary in [
          'Synthetic title canary 815',
          'synthetic-secret-canary-815',
          'demo@null.example',
          'https://mail.null.example',
          'synthetic-tag-canary',
        ]) {
          expect(
            contents.contains(canary),
            isFalse,
            reason: 'Plaintext reached a database file',
          );
        }
      }
      for (final change in await store.pendingChanges()) {
        expect(
          change.envelope.contains('synthetic-secret-canary-815'),
          isFalse,
        );
        EncryptedRecord.decode(change.envelope);
      }
    },
  );

  test(
    'failed outbox insert rolls back the encrypted record and revision',
    () async {
      final session = await store.unlock(_bytes('synthetic-master'));
      await session.put(_item('one'));
      await database.customStatement(
        "CREATE TRIGGER synthetic_interruption BEFORE INSERT ON local_vault_outbox BEGIN SELECT RAISE(ABORT, 'synthetic interruption'); END",
      );
      await expectLater(
        session.put(_item('one', title: 'Should roll back')),
        throwsA(isA<VaultStorageException>()),
      );
      expect(session.items.single.title, 'Synthetic mail');
      expect((await store.pendingChanges()).length, 1);
      store.lock();
      final reopened = await store.unlock(_bytes('synthetic-master'));
      expect(reopened.items.single.title, 'Synthetic mail');
    },
  );

  test(
    'folder cycles are refused and deleting a folder moves children to root',
    () async {
      final session = await store.unlock(_bytes('synthetic-master'));
      await session.put(_item('parent', type: 'folder'));
      await session.put(_item('child', type: 'folder', folder: 'parent'));
      await session.put(_item('entry', folder: 'child'));
      await expectLater(
        session.put(_item('parent', type: 'folder', folder: 'child')),
        throwsA(isA<VaultDataException>()),
      );
      await expectLater(
        session.put(_item('orphan', folder: 'missing')),
        throwsA(isA<VaultDataException>()),
      );
      await session.remove('parent');
      expect(
        session.items.singleWhere((item) => item.id == 'child').folderId,
        isNull,
      );
      expect(
        session.items.singleWhere((item) => item.id == 'entry').folderId,
        'child',
      );
      await session.remove('child');
      expect(session.items.single.folderId, isNull);
      store.lock();
      expect(
        (await store.unlock(_bytes('synthetic-master'))).items.single.folderId,
        isNull,
      );
    },
  );

  test(
    'search is an unlocked memory view and does not search secret values',
    () async {
      final session = await store.unlock(_bytes('synthetic-master'));
      await session.put(_item('one', tags: ['Personal'], favourite: true));
      expect(session.search('PERSONAL').single.id, 'one');
      expect(session.search('mail.null.example').single.id, 'one');
      expect(session.search('synthetic-secret-canary-815'), isEmpty);
      store.lock();
      expect(() => session.items, throwsA(isA<VaultLockedException>()));
      expect(
        () => session.search('mail'),
        throwsA(isA<VaultLockedException>()),
      );
    },
  );

  test(
    'wrong credentials and lock racing unlock never publish a session',
    () async {
      await expectLater(
        store.unlock(_bytes('synthetic-wrong')),
        throwsA(isA<VaultCryptoException>()),
      );
      expect(store.isLocked, isTrue);
      final pending = store.unlock(_bytes('synthetic-master'));
      store.lock();
      await expectLater(pending, throwsA(isA<VaultLockedException>()));
      expect(store.isLocked, isTrue);
      final session = await store.unlock(_bytes('synthetic-master'));
      await expectLater(
        store.initialize(prepared.header),
        throwsA(isA<VaultStorageException>()),
      );
      final pendingWrite = session.put(_item('one'));
      store.lock();
      await expectLater(pendingWrite, throwsA(isA<VaultLockedException>()));
      expect(store.isLocked, isTrue);
    },
  );
}
