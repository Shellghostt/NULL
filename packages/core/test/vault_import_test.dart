import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:null_core/null_core.dart';
import 'package:null_core/src/local_vault_database.dart';
import 'package:test/test.dart';

Uint8List _bytes(String value) => Uint8List.fromList(utf8.encode(value));
void main() {
  test('Chrome preview handles BOM, multiline quotes and exact duplicates', () {
    final existing = VaultItem(
      id: 'existing',
      type: 'login',
      title: 'Demo',
      fields: {
        'username': 'demo',
        'website': 'https://null.example',
        'password': 'synthetic-password',
      },
    );
    final preview = VaultCsv.preview(
      _bytes(
        '\ufeffname,url,username,password,note\r\nDemo,https://null.example,demo,synthetic-password,"Line one\nLine two"\r\nOther,https://other.example,demo,synthetic-other,\r\n',
      ),
      existing: [existing],
    );
    expect(preview.format, 'Chrome');
    expect(preview.rows.length, 2);
    expect(preview.rows.first.fields['note'], 'Line one\nLine two');
    // Notes are part of exact equality; a changed note remains a distinct record.
    expect(preview.duplicateCount, 0);
    final duplicate = VaultCsv.preview(
      _bytes(
        'name,url,username,password\nDemo,https://null.example,demo,synthetic-password\nDemo,https://null.example,demo,synthetic-password\n',
      ),
      existing: [existing],
    );
    expect(duplicate.duplicateCount, 2);
    expect(duplicate.selectedRows, isEmpty);
    preview.dispose();
    duplicate.dispose();
    expect(() => preview.rows, throwsA(isA<VaultImportException>()));
  });
  test('Bitwarden retains folders, notes, favourites and TOTP; reports unsupported rows', () {
    final data = _bytes(
      'folder,favorite,type,name,notes,fields,reprompt,login_uri,login_username,login_password,login_totp\nWork,1,login,Demo,Note,,,https://null.example,demo,synthetic-password,GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ\n,0,note,Synthetic note,Multiline note,,,,,,\n,0,card,Unsupported,,,,,,,\n',
    );
    final preview = VaultCsv.preview(data);
    expect(preview.format, 'Bitwarden');
    expect(preview.rows.length, 2);
    expect(preview.rejectedCount, 1);
    expect(preview.rows.first.folder, 'Work');
    expect(preview.rows.first.favourite, isTrue);
    expect(preview.rows.first.fields['totp'], isNotEmpty);
    expect(preview.rows.last.type, 'note');
    preview.dispose();
  });
  test('unsupported/custom data, malformed and overlarge input fail without dumping values', () {
    for (final input in [
      'name,url,username,password\n"unfinished,https://null.example,demo,synthetic-secret',
      'name,name,url,username,password\nA,A,https://null.example,demo,synthetic-secret',
      'unknown,column\nsynthetic-secret,value',
    ]) {
      expect(
        () => VaultCsv.preview(_bytes(input)),
        throwsA(isA<VaultImportException>()),
      );
    }
    final custom = VaultCsv.preview(
      _bytes(
        'folder,favorite,type,name,notes,fields,reprompt,login_uri,login_username,login_password,login_totp\n,0,login,Demo,,custom-field,,,demo,synthetic-secret,\n',
      ),
    );
    expect(custom.rejectedCount, 1);
    expect(custom.rows, isEmpty);
    custom.dispose();
    expect(
      () => VaultCsv.preview(Uint8List(8 * 1024 * 1024 + 1)),
      throwsA(isA<VaultImportException>()),
    );
    expect(
      const VaultImportException().toString(),
      isNot(contains('synthetic-secret')),
    );
  });
  test(
    'batch import is encrypted and atomic when any outbox insert fails',
    () async {
      final directory = await Directory.systemTemp.createTemp('null-import-');
      final database = LocalVaultDatabase.forFile(
        File('${directory.path}/vault.sqlite'),
      );
      final store = await LocalVault.openDatabase(database);
      final crypto = await VaultCrypto.initialize();
      final created = await crypto.createVault(
        'import-test',
        _bytes('synthetic-master'),
      );
      try {
        await store.initialize(created.header);
        final session = await store.unlock(_bytes('synthetic-master'));
        final preview = VaultCsv.preview(
          _bytes(
            'name,url,username,password\nA,https://null.example,demo,synthetic-secret-A\nB,https://null.example,demo,synthetic-secret-B\n',
          ),
        );
        final items = preview.materialize(session);
        await database.customStatement(
          "CREATE TRIGGER abort_second BEFORE INSERT ON local_vault_outbox WHEN (SELECT COUNT(*) FROM local_vault_outbox) > 0 BEGIN SELECT RAISE(ABORT, 'synthetic interrupted import'); END",
        );
        await expectLater(
          session.putAll(items),
          throwsA(isA<VaultStorageException>()),
        );
        expect(session.items, isEmpty);
        expect(await store.pendingChanges(), isEmpty);
        await database.customStatement('DROP TRIGGER abort_second');
        await session.putAll(items);
        expect(session.items.length, 2);
        expect((await store.pendingChanges()).length, 2);
        preview.dispose();
      } finally {
        created.unlocked.dispose();
        created.recoveryKey.dispose();
        await store.close();
        await directory.delete(recursive: true);
      }
    },
  );
}
