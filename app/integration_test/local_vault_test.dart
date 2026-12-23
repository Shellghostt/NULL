import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:null_core/null_core.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'native encrypted vault survives restart without plaintext SQLite data',
    (tester) async {
      await tester.runAsync(() async {
        Uint8List bytes(String value) => Uint8List.fromList(utf8.encode(value));
        final directory = await Directory.systemTemp.createTemp(
          'null-synthetic-local-',
        );
        final file = File('${directory.path}/vault.sqlite');
        final crypto = await VaultCrypto.initialize();
        final created = await crypto.createVault(
          'native-local-test',
          bytes('synthetic-master-password'),
        );
        LocalVault? store;
        try {
          store = await LocalVault.open(file);
          await store.initialize(created.header);
          final session = await store.unlock(
            bytes('synthetic-master-password'),
          );
          await session.put(
            VaultItem(id: 'folder', type: 'folder', title: 'Synthetic folder'),
          );
          await session.put(
            VaultItem(
              id: 'one',
              type: 'login',
              title: 'Synthetic title canary 507',
              folderId: 'folder',
              tags: ['synthetic-tag-507'],
              favourite: true,
              fields: {
                'username': 'demo@null.example',
                'password': 'synthetic-secret-canary-507',
              },
            ),
          );
          for (final entry in directory.listSync().whereType<File>()) {
            final content = utf8.decode(
              await entry.readAsBytes(),
              allowMalformed: true,
            );
            expect(content.contains('Synthetic title canary 507'), isFalse);
            expect(content.contains('synthetic-secret-canary-507'), isFalse);
            expect(content.contains('synthetic-tag-507'), isFalse);
          }
          await store.close();
          store = await LocalVault.open(file);
          final reopened = await store.unlock(
            bytes('synthetic-master-password'),
          );
          expect(reopened.search('synthetic-tag-507').single.id, 'one');
          expect(
            reopened.items.singleWhere((item) => item.id == 'one').favourite,
            isTrue,
          );
          await reopened.remove('folder');
          expect(reopened.items.single.folderId, isNull);
          expect((await store.pendingChanges()).length, 4);
          store.lock();
          expect(() => reopened.items, throwsA(isA<VaultLockedException>()));
          await expectLater(
            store.unlock(bytes('synthetic-wrong-password')),
            throwsA(isA<VaultCryptoException>()),
          );
        } finally {
          await store?.close();
          created.unlocked.dispose();
          created.recoveryKey.dispose();
          await directory.delete(recursive: true);
        }
        binding.reportData = <String, Object>{'localVaultCheckCompleted': true};
      });
    },
  );
}
