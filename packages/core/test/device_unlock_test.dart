import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:null_core/null_core.dart';
import 'package:test/test.dart';

Uint8List bytes(String text) => Uint8List.fromList(utf8.encode(text));
void main() {
  test('device capsule authenticates key and exact header, clears inputs and respects lock', () async {
    final dir = await Directory.systemTemp.createTemp('null-device-unlock-'),
        store = await LocalVault.open(File('${dir.path}/vault.sqlite'));
    final crypto = await VaultCrypto.initialize(),
        created = await (await VaultCrypto.initialize()).createVault(
          'VVVVVVVVVVVVVVVVVVVVVV',
          bytes('NULL synthetic device master'),
        );
    try {
      await store.initialize(created.header);
      var local = await store.unlock(bytes('NULL synthetic device master'));
      await local.put(
        VaultItem(
          id: local.newRecordId(),
          type: 'note',
          title: 'Synthetic device unlock',
        ),
      );
      final capsule = local.createDeviceCapsule(),
          saved = Uint8List.fromList(capsule);
      store.lock();
      local = await store.unlockDeviceCapsule(capsule);
      expect(local.items.single.title, 'Synthetic device unlock');
      expect(capsule.every((v) => v == 0), isTrue);
      store.lock();
      local = await store.unlockDeviceCapsule(
        Uint8List.fromList(saved).asUnmodifiableView(),
      );
      expect(local.items.length, 1);
      final tampered = Uint8List.fromList(saved)..[10] ^= 1;
      store.lock();
      await expectLater(
        store.unlockDeviceCapsule(tampered),
        throwsA(isA<VaultCryptoException>()),
      );
      expect(tampered.every((v) => v == 0), isTrue);
      final changed = await crypto.unlock(
        created.header,
        bytes('NULL synthetic device master'),
      );
      await changed.changePassword(
        changed.header,
        bytes('NULL synthetic new device master'),
      );
      expect(
        () => crypto.unlockDeviceCapsule(
          changed.header,
          Uint8List.fromList(saved),
        ),
        throwsA(isA<VaultCryptoException>()),
      );
      changed.dispose();
      saved.fillRange(0, saved.length, 0);
    } finally {
      await store.close();
      created.unlocked.dispose();
      created.recoveryKey.dispose();
      await dir.delete(recursive: true);
    }
  });
}
