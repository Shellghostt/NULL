import 'dart:convert';
import 'dart:typed_data';

import 'package:null_core/null_core.dart';
import 'package:sodium/sodium_sumo.dart';
import 'package:test/test.dart';

Uint8List bytes(String text) => Uint8List.fromList(utf8.encode(text));
Uint8List hex(String text) => Uint8List.fromList([
  for (var i = 0; i < text.length; i += 2)
    int.parse(text.substring(i, i + 2), radix: 16),
]);

void main() {
  late VaultCrypto crypto;
  setUpAll(() async => crypto = await VaultCrypto.initialize());

  test('native Argon2id matches libsodium 1.0.20 published fixture', () async {
    final sodium = await SodiumSumoInit.init();
    final password = hex(
      'a347ae92bce9f80f6f595a4480fc9c2fe7e7d7148d371e9487d75f5c23008ffae0'
      '65577a928febd9b1973a5a95073acdbeb6a030cfc0d79caa2dc5cd011cef02c08d'
      'a232d76d52dfbca38ca8dcbd665b17d1665f7cf5fe59772ec909733b24de97d6f5'
      '8d220b20c60d7c07ec1fd93c52c31020300c6c1facd77937a597c7a6',
    );
    final result = sodium.crypto.pwhash.callRaw(
      outLen: 155,
      password: Int8List.view(password.buffer),
      salt: hex('5541fbc995d5c197ba290346d2c559de'),
      opsLimit: 5,
      memLimit: 7256678,
      alg: CryptoPwhashAlgorithm.argon2id13,
    );
    addTearDown(result.dispose);
    expect(
      result.extractBytes(),
      hex(
        '18acec5d6507739f203d1f5d9f1d862f7c2cdac4f19d2bdff64487e60d969e3c'
        'ed615337b9eec6ac4461c6ca07f0939741e57c24d0005c7ea171a0ee1e734824'
        '9d135b38f222e4dad7b9a033ed83f5ca27277393e316582033c74affe2566a2bea'
        '47f91f0fd9fe49ece7e1f79f3ad6e9b23e0277c8ecc4b313225748dd2a80f567'
        '9534a0700e246a79a49b3f74eb89ec6205fe1eeb941c73b1fcf1',
      ),
    );
  });

  test(
    'authentication domains differ and KDF concurrency is bounded',
    () async {
      final created = await crypto.createVault(
        'auth-test',
        bytes('synthetic-password'),
      );
      addTearDown(created.unlocked.dispose);
      addTearDown(created.recoveryKey.dispose);
      final pending = crypto.passwordAuthentication(
        created.header,
        bytes('synthetic-password'),
      );
      await expectLater(
        crypto.unlock(created.header, bytes('synthetic-password')),
        throwsA(isA<VaultCryptoException>()),
      );
      final auth = await pending;
      addTearDown(auth.dispose);
      final repeated = await crypto.passwordAuthentication(
        created.header,
        bytes('synthetic-password'),
      );
      addTearDown(repeated.dispose);
      expect(auth.extractBytes(), repeated.extractBytes());
      final recoveryAuth = crypto.recoveryAuthentication(created.recoveryKey);
      addTearDown(recoveryAuth.dispose);
      expect(auth.extractBytes(), isNot(recoveryAuth.extractBytes()));
      expect(
        recoveryAuth.extractBytes(),
        isNot(created.recoveryKey.extractBytes()),
      );
      expect(
        () => crypto.recover(created.header, recoveryAuth),
        throwsA(isA<VaultCryptoException>()),
      );
      final running = created.unlocked.changePassword(
        created.header,
        bytes('synthetic-new'),
      );
      created.unlocked.dispose();
      await expectLater(running, throwsA(isA<VaultCryptoException>()));
      final reopened = await crypto.unlock(
        created.header,
        bytes('synthetic-password'),
      );
      reopened.dispose();
    },
  );

  test(
    'AAD protects edited identity even when the caller expects it',
    () async {
      final created = await crypto.createVault(
        'aad-test',
        bytes('synthetic-password'),
      );
      addTearDown(created.unlocked.dispose);
      addTearDown(created.recoveryKey.dispose);
      final original = created.unlocked.sealRecord(
        'one',
        'note',
        bytes('synthetic'),
      );
      for (final field in ['recordId', 'type']) {
        final json = jsonDecode(original.encode()) as Map<String, dynamic>;
        json[field] = field == 'type' ? 'login' : 'two';
        final record = EncryptedRecord.decode(jsonEncode(json));
        expect(
          () =>
              created.unlocked.openRecord(record, record.recordId, record.type),
          throwsA(isA<VaultCryptoException>()),
        );
      }
      final other = await crypto.createVault(
        'other-vault',
        bytes('synthetic-password'),
      );
      addTearDown(other.unlocked.dispose);
      addTearDown(other.recoveryKey.dispose);
      await expectLater(
        other.unlocked.changePassword(created.header, bytes('synthetic-new')),
        throwsA(isA<VaultCryptoException>()),
      );
      expect(
        () => other.unlocked.openRecord(original, 'one', 'note'),
        throwsA(isA<VaultCryptoException>()),
      );
      final json = jsonDecode(original.encode()) as Map<String, dynamic>;
      for (final invalid in [
        {...json, 'version': 2},
        {...json, 'type': 'unknown'},
        {...json, 'nonce': base64Encode(Uint8List(23))},
        {...json, 'ciphertext': base64Encode(Uint8List(15))},
        {...json, 'extra': 'value'},
        {...json, 'recordId': 'id\n'},
      ]) {
        expect(
          () => EncryptedRecord.decode(jsonEncode(invalid)),
          throwsA(isA<VaultCryptoException>()),
        );
      }
    },
  );

  test('native HKDF matches RFC 5869 A.3 published output', () async {
    final sodium = await SodiumSumoInit.init();
    final hkdf = sodium.crypto.kdfHkdfSha256;
    final prk = hkdf.extract(ikm: Uint8List.fromList(List.filled(22, 11)));
    final output = hkdf.expand(masterKey: prk, context: '', outLen: 42);
    addTearDown(prk.dispose);
    addTearDown(output.dispose);
    expect(
      output.extractBytes(),
      hex(
        '8da4e775a563c18f715f802a063c5a31b'
        '8a11f5c5ee1879ec3454e5f3c738d2d'
        '9d201395faa4b61a96c8',
      ),
    );
  });

  test('native AEAD matches libsodium 1.0.20 published fixture', () async {
    final sodium = await SodiumSumoInit.init();
    final key = sodium.secureCopy(
      Uint8List.fromList(List.generate(32, (i) => 128 + i)),
    );
    addTearDown(key.dispose);
    final result = sodium.crypto.aeadXChaCha20Poly1305IETF.encrypt(
      message: bytes(
        "Ladies and Gentlemen of the class of '99: If I could offer you "
        'only one tip for the future, sunscreen would be it.',
      ),
      nonce: hex('07000000404142434445464748494a4b4c4d4e4f50515253'),
      key: key,
      additionalData: hex('50515253c0c1c2c3c4c5c6c7'),
    );
    expect(
      result,
      hex(
        'f8ebea4875044066fc162a0604e171feecfb3d20425248563bcfd5a155dcc47b'
        'bda70b86e5ab9b55002bd1274c02db35321acd7af8b2e2d25015e136b7679458'
        'e9f43243bf719d639badb5feac03f80a19a96ef10cb1d15333a837b90946ba38'
        '54ee74da3f2585efc7e1e170e17e15e563e77601f4f85cafa8e5877614e143e6'
        '8420',
      ),
    );
  });

  test(
    'create, reopen, change password and recover preserve encrypted data',
    () async {
      final created = await crypto.createVault(
        'test-vault',
        bytes('synthetic-password-A'),
      );
      addTearDown(created.unlocked.dispose);
      addTearDown(created.recoveryKey.dispose);
      final record = created.unlocked.sealRecord(
        'record-1',
        'login',
        bytes('synthetic payload'),
      );
      final header = VaultHeader.decode(created.header.encode());
      final reopened = await crypto.unlock(
        header,
        bytes('synthetic-password-A'),
      );
      addTearDown(reopened.dispose);
      expect(
        reopened.openRecord(
          EncryptedRecord.decode(record.encode()),
          'record-1',
          'login',
        ),
        bytes('synthetic payload'),
      );
      await expectLater(
        crypto.unlock(header, bytes('synthetic-wrong')),
        throwsA(isA<VaultCryptoException>()),
      );
      final changed = await reopened.changePassword(
        header,
        bytes('synthetic-password-B'),
      );
      expect(changed.kdf.salt, isNot(header.kdf.salt));
      expect(changed.password.nonce, isNot(header.password.nonce));
      await expectLater(
        crypto.unlock(changed, bytes('synthetic-password-A')),
        throwsA(isA<VaultCryptoException>()),
      );
      final updated = await crypto.unlock(
        changed,
        bytes('synthetic-password-B'),
      );
      addTearDown(updated.dispose);
      expect(
        updated.openRecord(record, 'record-1', 'login'),
        bytes('synthetic payload'),
      );
      final recovered = crypto.recover(changed, created.recoveryKey);
      addTearDown(recovered.dispose);
      final restoredHeader = await recovered.changePassword(
        changed,
        bytes('synthetic-password-C'),
      );
      final restored = await crypto.unlock(
        restoredHeader,
        bytes('synthetic-password-C'),
      );
      addTearDown(restored.dispose);
      expect(
        restored.openRecord(record, 'record-1', 'login'),
        bytes('synthetic payload'),
      );
    },
  );

  test(
    'tampering, context swaps and wrong recovery key are rejected',
    () async {
      final created = await crypto.createVault(
        'test-vault',
        bytes('synthetic-password'),
      );
      addTearDown(created.unlocked.dispose);
      addTearDown(created.recoveryKey.dispose);
      final unlocked = created.unlocked;
      final record = unlocked.sealRecord(
        'record-1',
        'note',
        bytes('synthetic'),
      );
      expect(
        () => unlocked.openRecord(record, 'record-2', 'note'),
        throwsA(isA<VaultCryptoException>()),
      );
      expect(
        () => unlocked.openRecord(record, 'record-1', 'login'),
        throwsA(isA<VaultCryptoException>()),
      );
      for (final field in [
        'nonce',
        'ciphertext',
        'vaultId',
        'recordId',
        'type',
      ]) {
        final json = jsonDecode(record.encode()) as Map<String, dynamic>;
        if (field == 'nonce' || field == 'ciphertext') {
          final data = base64Decode(json[field] as String)..[0] ^= 1;
          json[field] = base64Encode(data);
        } else {
          json[field] = field == 'type' ? 'login' : 'changed-id';
        }
        final changed = EncryptedRecord.decode(jsonEncode(json));
        expect(
          () => unlocked.openRecord(changed, 'record-1', 'note'),
          throwsA(isA<VaultCryptoException>()),
        );
      }
      final sodium = await SodiumSumoInit.init();
      final wrongKey = sodium.crypto.aeadXChaCha20Poly1305IETF.keygen();
      addTearDown(wrongKey.dispose);
      expect(
        () => crypto.recover(created.header, wrongKey),
        throwsA(isA<VaultCryptoException>()),
      );
      for (final field in ['password', 'recovery']) {
        final json =
            jsonDecode(created.header.encode()) as Map<String, dynamic>;
        final box = json[field] as Map<String, dynamic>;
        final cipher = base64Decode(box['ciphertext'] as String)..[0] ^= 1;
        box['ciphertext'] = base64Encode(cipher);
        final header = VaultHeader.decode(jsonEncode(json));
        if (field == 'password') {
          await expectLater(
            crypto.unlock(header, bytes('synthetic-password')),
            throwsA(isA<VaultCryptoException>()),
          );
        } else {
          expect(
            () => crypto.recover(header, created.recoveryKey),
            throwsA(isA<VaultCryptoException>()),
          );
          await expectLater(
            crypto.unlock(header, bytes('synthetic-password')),
            throwsA(isA<VaultCryptoException>()),
          );
        }
      }
    },
  );

  test('bounds, unknown formats and disposal fail safely', () async {
    final created = await crypto.createVault(
      'test-vault',
      bytes('synthetic-password'),
    );
    addTearDown(created.recoveryKey.dispose);
    addTearDown(created.unlocked.dispose);
    final headerJson =
        jsonDecode(created.header.encode()) as Map<String, dynamic>;
    for (final value in [0, -1, 67108865, 1 << 40, 67108864.0, '67108864']) {
      final json = jsonDecode(created.header.encode()) as Map<String, dynamic>;
      (json['kdf'] as Map<String, dynamic>)['memory'] = value;
      expect(
        () => VaultHeader.decode(jsonEncode(json)),
        throwsA(isA<VaultCryptoException>()),
      );
    }
    for (final malformed in [
      '{}',
      '[]',
      '{',
      '${' ' * 8193}',
      jsonEncode({...headerJson, 'version': 2}),
      jsonEncode({...headerJson, 'extra': true}),
      jsonEncode({...headerJson, 'vaultId': '../bad'}),
      jsonEncode({
        ...headerJson,
        'kdf': {...headerJson['kdf'] as Map, 'salt': 'AA'},
      }),
    ]) {
      expect(
        () => VaultHeader.decode(malformed),
        throwsA(isA<VaultCryptoException>()),
      );
    }
    final unlocked = created.unlocked;
    final empty = unlocked.sealRecord('empty', 'note', Uint8List(0));
    expect(unlocked.openRecord(empty, 'empty', 'note'), isEmpty);
    final again = unlocked.sealRecord('empty', 'note', Uint8List(0));
    expect(again.nonce, isNot(empty.nonce));
    expect(
      () => unlocked.sealRecord('too-large', 'note', Uint8List(1048577)),
      throwsA(isA<VaultCryptoException>()),
    );
    await expectLater(
      crypto.unlock(created.header, Uint8List(0)),
      throwsA(isA<VaultCryptoException>()),
    );
    await expectLater(
      crypto.unlock(created.header, Uint8List(1025)),
      throwsA(isA<VaultCryptoException>()),
    );
    unlocked.dispose();
    unlocked.dispose();
    expect(
      () => unlocked.openRecord(empty, 'empty', 'note'),
      throwsA(isA<VaultCryptoException>()),
    );
    expect(
      () => unlocked.sealRecord('empty', 'note', Uint8List(0)),
      throwsA(isA<VaultCryptoException>()),
    );
  });
}
