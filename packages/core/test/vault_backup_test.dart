import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:null_core/null_core.dart';
import 'package:null_core/src/local_vault_database.dart';
import 'package:test/test.dart';

Uint8List _bytes(String value) => Uint8List.fromList(utf8.encode(value));
void main() {
  test(
    'locking a queued restore leaves the destination uninitialized',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'null-restore-cancel-',
      );
      final store = await LocalVault.open(
        File('${directory.path}/vault.sqlite'),
      );
      final crypto = await VaultCrypto.initialize();
      final created = await crypto.createVault(
        'cancelled-restore',
        _bytes('synthetic-master'),
      );
      try {
        final pending = store.initializeCreated(created, [
          VaultItem(id: 'one', type: 'note', title: 'Synthetic restored note'),
        ]);
        store.lock();
        await expectLater(pending, throwsA(isA<VaultLockedException>()));
        expect(await store.exists, isFalse);
      } finally {
        created.unlocked.dispose();
        created.recoveryKey.dispose();
        await store.close();
        await directory.delete(recursive: true);
      }
    },
  );
  final items = [
    VaultItem(id: 'folder', type: 'folder', title: 'Synthetic backup folder'),
    VaultItem(
      id: 'login',
      type: 'login',
      title: 'Synthetic backup canary',
      folderId: 'folder',
      tags: ['synthetic-tag'],
      favourite: true,
      review: VaultReview(originalId: 'original_login', localDeleted: false),
      autofill: AutofillPolicy(
        associations: [
          AutofillAssociation(
            package: 'com.example.synthetic',
            certificate: 'a' * 64,
            browser: false,
          ),
        ],
        additionalHosts: ['extra.null.example'],
      ),
      fields: {
        'password': 'synthetic-backup-secret',
        'totp': 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ',
      },
    ),
  ];
  test('independent backup password restores authenticated items into fresh storage', () async {
    final password = _bytes('synthetic-backup-password');
    final encoded = await VaultBackup.encode(items, password);
    expect(password.every((byte) => byte == 0), isTrue);
    expect(utf8.decode(encoded).contains('synthetic-backup-secret'), isFalse);
    expect(utf8.decode(encoded).contains('Synthetic backup canary'), isFalse);
    final snapshot = await VaultBackup.decode(
      encoded,
      _bytes('synthetic-backup-password'),
    );
    expect(snapshot.items.last.fields['password'], 'synthetic-backup-secret');
    expect(snapshot.items.last.folderId, 'folder');
    expect(snapshot.items.last.favourite, isTrue);
    expect(
      jsonEncode(snapshot.items.last.autofill!.toJson()),
      jsonEncode(items.last.autofill!.toJson()),
    );
    expect(snapshot.items.last.review!.originalId, 'original_login');
    final directory = await Directory.systemTemp.createTemp('null-backup-');
    final file = File('${directory.path}/vault.sqlite');
    final crypto = await VaultCrypto.initialize();
    final created = await crypto.createVault(
      'restored-local',
      _bytes('synthetic-new-master'),
    );
    final store = await LocalVault.open(file);
    try {
      await store.initializeCreated(created, snapshot.items);
      final session = await store.unlock(_bytes('synthetic-new-master'));
      expect(session.items.length, 2);
      final restoredLogin = session.items.singleWhere(
        (item) => item.id == 'login',
      );
      expect(
        jsonEncode(restoredLogin.autofill!.toJson()),
        jsonEncode(items.last.autofill!.toJson()),
      );
      expect(restoredLogin.review!.originalId, 'original_login');
      expect(AutofillMatcher.eligible(restoredLogin), isFalse);
      expect(
        session.items.singleWhere((item) => item.id == 'login').fields['totp'],
        items.last.fields['totp'],
      );
      expect((await store.pendingChanges()).length, 2);
      await expectLater(
        store.initializeCreated(created, snapshot.items),
        throwsA(isA<VaultStorageException>()),
      );
    } finally {
      snapshot.dispose();
      expect(() => snapshot.items, throwsA(isA<VaultBackupException>()));
      created.unlocked.dispose();
      created.recoveryKey.dispose();
      await store.close();
      await directory.delete(recursive: true);
    }
  });
  test(
    'wrong credentials, mutation, omission, reordering and extras are rejected',
    () async {
      final encoded = await VaultBackup.encode(
        items,
        _bytes('synthetic-backup-password'),
      );
      await expectLater(
        VaultBackup.decode(encoded, _bytes('synthetic-wrong')),
        throwsA(isA<VaultBackupException>()),
      );
      for (final variant in ['omit', 'extra', 'reorder', 'version', 'cipher']) {
        final data = jsonDecode(utf8.decode(encoded)) as Map<String, dynamic>;
        final records = data['records'] as List;
        switch (variant) {
          case 'omit':
            records.removeLast();
          case 'extra':
            records.add(records.last);
          case 'reorder':
            data['records'] = records.reversed.toList();
          case 'version':
            data['version'] = 2;
          case 'cipher':
            (records.last as Map)['ciphertext'] = 'AAAA';
        }
        await expectLater(
          VaultBackup.decode(
            _bytes(jsonEncode(data)),
            _bytes('synthetic-backup-password'),
          ),
          throwsA(isA<VaultBackupException>()),
        );
      }
    },
  );
  test(
    'restore transaction rollback leaves a fresh destination untouched',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'null-backup-abort-',
      );
      final database = LocalVaultDatabase.forFile(
        File('${directory.path}/vault.sqlite'),
      );
      final store = await LocalVault.openDatabase(database);
      final crypto = await VaultCrypto.initialize();
      final created = await crypto.createVault(
        'atomic-restore',
        _bytes('synthetic-master'),
      );
      try {
        await store.exists;
        await database.customStatement(
          "CREATE TRIGGER abort_restore BEFORE INSERT ON local_vault_outbox BEGIN SELECT RAISE(ABORT, 'synthetic interrupted save'); END",
        );
        await expectLater(
          store.initializeCreated(created, items),
          throwsA(isA<VaultStorageException>()),
        );
        expect(await store.exists, isFalse);
        expect(
          (await database.select(database.localVaultRecords).get()),
          isEmpty,
        );
      } finally {
        created.unlocked.dispose();
        created.recoveryKey.dispose();
        await store.close();
        await directory.delete(recursive: true);
      }
    },
  );
}
