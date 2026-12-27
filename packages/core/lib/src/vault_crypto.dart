import 'dart:convert';
import 'dart:typed_data';

import 'package:sodium/sodium_sumo.dart';

/// Deliberately contains no credential, input, or native exception detail.
final class VaultCryptoException implements Exception {
  const VaultCryptoException();
  @override
  String toString() => 'Vault cryptographic operation failed.';
}

Never _fail() => throw const VaultCryptoException();
T _guard<T>(T Function() action) {
  try {
    return action();
  } catch (_) {
    return _fail();
  }
}

void _id(String value) {
  if (value.isEmpty ||
      value.length > 128 ||
      RegExp('[^a-zA-Z0-9_-]').hasMatch(value)) {
    _fail();
  }
}

const _types = {'login', 'note', 'apiKey', 'sshKey', 'folder'};
void _type(String value) {
  if (!_types.contains(value)) _fail();
}

Map<String, dynamic> _object(Object? value, Set<String> fields) {
  if (value is! Map<String, dynamic> ||
      value.length != fields.length ||
      !fields.every(value.containsKey)) {
    _fail();
  }
  return value;
}

String _text(Object? value) => value is String ? value : _fail();
void _exactInt(Object? value, int expected) {
  if (value is! int || value != expected) _fail();
}

Uint8List _binary(String value, int minimum, int maximum) {
  if (value.length > ((maximum + 2) ~/ 3) * 4) _fail();
  final decoded = base64Decode(value);
  if (decoded.length < minimum ||
      decoded.length > maximum ||
      base64Encode(decoded) != value) {
    _fail();
  }
  return decoded;
}

Object? _decode(String input, int limit) {
  if (input.length > limit || utf8.encode(input).length > limit) _fail();
  return jsonDecode(input);
}

Uint8List _aad(List<Object> fields) =>
    Uint8List.fromList(utf8.encode(jsonEncode(fields)));

final class KdfConfig {
  KdfConfig._(this.salt);
  final String salt;
  static const memory = 67108864;
  static const operations = 3;
  static const algorithm = 'argon2id13';
  factory KdfConfig._parse(Object? value) {
    final map = _object(value, {'algorithm', 'salt', 'memory', 'operations'});
    if (map['algorithm'] != algorithm) _fail();
    _exactInt(map['memory'], memory);
    _exactInt(map['operations'], operations);
    final salt = _text(map['salt']);
    _binary(salt, 16, 16);
    return KdfConfig._(salt);
  }
  Map<String, Object> _json() => {
    'algorithm': algorithm,
    'salt': salt,
    'memory': memory,
    'operations': operations,
  };
}

final class EncryptedBox {
  EncryptedBox._(this.nonce, this.ciphertext);
  final String nonce;
  final String ciphertext;
  factory EncryptedBox._parse(Object? value, int minimum, int maximum) {
    final map = _object(value, {'nonce', 'ciphertext'});
    final nonce = _text(map['nonce']);
    final cipher = _text(map['ciphertext']);
    _binary(nonce, 24, 24);
    _binary(cipher, minimum, maximum);
    return EncryptedBox._(nonce, cipher);
  }
  Map<String, Object> _json() => {'nonce': nonce, 'ciphertext': ciphertext};
}

final class VaultHeader {
  VaultHeader._(this.vaultId, this.kdf, this.password, this.recovery);
  final String vaultId;
  final KdfConfig kdf;
  final EncryptedBox password;
  final EncryptedBox recovery;
  factory VaultHeader.decode(String input) => _guard(() {
    final map = _object(_decode(input, 8192), {
      'version',
      'vaultId',
      'kdf',
      'password',
      'recovery',
    });
    _exactInt(map['version'], 1);
    final vaultId = _text(map['vaultId']);
    _id(vaultId);
    return VaultHeader._(
      vaultId,
      KdfConfig._parse(map['kdf']),
      EncryptedBox._parse(map['password'], 48, 48),
      EncryptedBox._parse(map['recovery'], 48, 48),
    );
  });
  String encode() => jsonEncode({
    'version': 1,
    'vaultId': vaultId,
    'kdf': kdf._json(),
    'password': password._json(),
    'recovery': recovery._json(),
  });
  Uint8List get _passwordAad => _aad([
    'NULL',
    1,
    'password',
    vaultId,
    KdfConfig.algorithm,
    kdf.salt,
    KdfConfig.memory,
    KdfConfig.operations,
    recovery.nonce,
    recovery.ciphertext,
  ]);
  Uint8List get _recoveryAad => _aad(['NULL', 1, 'recovery', vaultId]);
}

final class EncryptedRecord {
  EncryptedRecord._(this.vaultId, this.recordId, this.type, this._box);
  final String vaultId;
  final String recordId;
  final String type;
  final EncryptedBox _box;
  String get nonce => _box.nonce;
  factory EncryptedRecord.decode(String input) => _guard(() {
    final map = _object(_decode(input, 2097152), {
      'version',
      'vaultId',
      'recordId',
      'type',
      'nonce',
      'ciphertext',
    });
    _exactInt(map['version'], 1);
    final vaultId = _text(map['vaultId']);
    final recordId = _text(map['recordId']);
    final type = _text(map['type']);
    _id(vaultId);
    _id(recordId);
    _type(type);
    return EncryptedRecord._(
      vaultId,
      recordId,
      type,
      EncryptedBox._parse(
        {'nonce': map['nonce'], 'ciphertext': map['ciphertext']},
        16,
        1048592,
      ),
    );
  });
  String encode() => jsonEncode({
    'version': 1,
    'vaultId': vaultId,
    'recordId': recordId,
    'type': type,
    ..._box._json(),
  });
  Uint8List get _context =>
      _aad(['NULL', 1, 'record', vaultId, recordId, type]);
}

/// Caller owns all three returned resources; dispose both secure handles.
final class CreatedVault {
  CreatedVault._(this.header, this.unlocked, this.recoveryKey);
  final VaultHeader header;
  final UnlockedVault unlocked;
  final SecureKey recoveryKey;
}

/// Native libsodium adapter. No persistence, network, or logging.
final class VaultCrypto {
  VaultCrypto._(this._sodium);
  final SodiumSumo _sodium;
  static bool _kdfPending = false;
  static Future<VaultCrypto> initialize() async {
    try {
      return VaultCrypto._(await SodiumSumoInit.init());
    } catch (_) {
      return _fail();
    }
  }

  SecureKey _domain(SecureKey root, String label) {
    final hkdf = _sodium.crypto.kdfHkdfSha256;
    final prk = root.runUnlockedSync((value) => hkdf.extract(ikm: value));
    try {
      return hkdf.expand(masterKey: prk, context: 'NULL/v1/$label', outLen: 32);
    } finally {
      prk.dispose();
    }
  }

  Future<SecureKey> _passwordKey(
    Uint8List password,
    KdfConfig config, {
    String domain = 'password-wrap',
  }) async {
    if (password.isEmpty || password.length > 1024 || _kdfPending) _fail();
    _kdfPending = true;
    SecureKey? copy;
    SecureKey? root;
    try {
      final sodium = _sodium;
      copy = sodium.secureCopy(password);
      // Capture only sodium and public config. Transfer native keys via the
      // binding helper, which disposes its isolate-side key copies.
      root = await sodium.runIsolated<SecureKey>(
        (keys, _) => keys.single.runUnlockedSync(
          (value) => sodium.crypto.pwhash.callRaw(
            outLen: 32,
            password: Int8List.view(
              value.buffer,
              value.offsetInBytes,
              value.length,
            ),
            salt: base64Decode(config.salt),
            opsLimit: KdfConfig.operations,
            memLimit: KdfConfig.memory,
            alg: CryptoPwhashAlgorithm.argon2id13,
          ),
        ),
        secureKeys: [copy],
      );
      return _domain(root, domain);
    } catch (_) {
      return _fail();
    } finally {
      root?.dispose();
      copy?.dispose();
      _kdfPending = false;
    }
  }

  /// Separate TLS authentication credential; never use for encryption.
  /// Caller owns/disposes the result. This does not verify the password.
  Future<SecureKey> passwordAuthentication(
    VaultHeader header,
    Uint8List password,
  ) => _passwordKey(password, header.kdf, domain: 'authentication');

  /// Separate recovery authentication credential, not the recovery wrapping key.
  SecureKey recoveryAuthentication(SecureKey recoveryKey) =>
      _guard<SecureKey>(() {
        if (recoveryKey.length != 32) _fail();
        return _domain(recoveryKey, 'recovery-authentication');
      });

  EncryptedBox _seal(SecureKey key, Uint8List plaintext, Uint8List aad) {
    final nonce = _sodium.randombytes.buf(24);
    final cipher = _sodium.crypto.aeadXChaCha20Poly1305IETF.encrypt(
      message: plaintext,
      nonce: nonce,
      key: key,
      additionalData: aad,
    );
    return EncryptedBox._(base64Encode(nonce), base64Encode(cipher));
  }

  Uint8List _open(SecureKey key, EncryptedBox box, Uint8List aad) =>
      _sodium.crypto.aeadXChaCha20Poly1305IETF.decrypt(
        cipherText: base64Decode(box.ciphertext),
        nonce: base64Decode(box.nonce),
        key: key,
        additionalData: aad,
      );

  KdfConfig _newConfig() =>
      KdfConfig._(base64Encode(_sodium.randombytes.buf(16)));

  Future<CreatedVault> createVault(String vaultId, Uint8List password) async {
    _id(vaultId);
    final config = _newConfig();
    final wrapping = await _passwordKey(password, config);
    SecureKey? vaultKey;
    SecureKey? recoveryKey;
    SecureKey? recoveryWrap;
    try {
      vaultKey = _sodium.crypto.aeadXChaCha20Poly1305IETF.keygen();
      recoveryKey = _sodium.crypto.aeadXChaCha20Poly1305IETF.keygen();
      recoveryWrap = _domain(recoveryKey, 'recovery-wrap');
      final placeholder = EncryptedBox._('', '');
      final context = VaultHeader._(vaultId, config, placeholder, placeholder);
      final recoveryBox = vaultKey.runUnlockedSync(
        (key) => _seal(recoveryWrap!, key, context._recoveryAad),
      );
      final passwordContext = VaultHeader._(
        vaultId,
        config,
        placeholder,
        recoveryBox,
      );
      final passwordBox = vaultKey.runUnlockedSync(
        (key) => _seal(wrapping, key, passwordContext._passwordAad),
      );
      final header = VaultHeader._(vaultId, config, passwordBox, recoveryBox);
      return CreatedVault._(
        header,
        UnlockedVault._(this, header, vaultKey),
        recoveryKey,
      );
    } catch (_) {
      vaultKey?.dispose();
      recoveryKey?.dispose();
      return _fail();
    } finally {
      wrapping.dispose();
      recoveryWrap?.dispose();
    }
  }

  UnlockedVault _unwrap(
    VaultHeader header,
    SecureKey wrapping,
    EncryptedBox box,
    Uint8List aad,
  ) {
    final raw = _open(wrapping, box, aad);
    try {
      if (raw.length != 32) _fail();
      return UnlockedVault._(this, header, _sodium.secureCopy(raw));
    } finally {
      raw.fillRange(0, raw.length, 0);
    }
  }

  Future<UnlockedVault> unlock(VaultHeader header, Uint8List password) async {
    final wrapping = await _passwordKey(password, header.kdf);
    try {
      return _guard<UnlockedVault>(
        () => _unwrap(header, wrapping, header.password, header._passwordAad),
      );
    } finally {
      wrapping.dispose();
    }
  }

  /// Only for a capsule released by an authenticated platform key operation.
  /// Consumes all input bytes and authenticates the exact canonical header.
  UnlockedVault unlockDeviceCapsule(VaultHeader header, Uint8List input) {
    final capsule = Uint8List.fromList(input);
    try {
      input.fillRange(0, input.length, 0);
    } on UnsupportedError {
      /* VM-owned transport view. */
    }
    UnlockedVault? owned;
    try {
      return _guard(() {
        if (capsule.length < 34 || capsule.length > 4096 || capsule[0] != 1) {
          _fail();
        }
        final key = Uint8List.fromList(capsule.sublist(1, 33));
        try {
          owned = UnlockedVault._(this, header, _sodium.secureCopy(key));
        } finally {
          key.fillRange(0, key.length, 0);
        }
        final proof = EncryptedRecord.decode(utf8.decode(capsule.sublist(33)));
        final plain = owned!.openRecord(proof, 'NULL_device_unlock_v1', 'note');
        try {
          if (utf8.decode(plain) != header.encode()) _fail();
        } finally {
          plain.fillRange(0, plain.length, 0);
        }
        final result = owned!;
        owned = null;
        return result;
      });
    } finally {
      owned?.dispose();
      capsule.fillRange(0, capsule.length, 0);
    }
  }

  UnlockedVault recover(VaultHeader header, SecureKey recoveryKey) => _guard(
    () {
      if (recoveryKey.length != 32) _fail();
      final wrapping = _domain(recoveryKey, 'recovery-wrap');
      try {
        return _unwrap(header, wrapping, header.recovery, header._recoveryAad);
      } finally {
        wrapping.dispose();
      }
    },
  );
}

/// Owns a native vault key. Caller clears returned plaintext and disposes on lock.
final class UnlockedVault {
  /// The caller immediately gives this bounded buffer to the OS key operation,
  /// then wipes it. Never persist it without platform authenticated encryption.
  Uint8List createDeviceCapsule() => _guard(() {
    final plain = Uint8List.fromList(utf8.encode(_header.encode())),
        key = _activeKey.extractBytes();
    try {
      final proof = utf8.encode(
        sealRecord('NULL_device_unlock_v1', 'note', plain).encode(),
      );
      final output = Uint8List(33 + proof.length)..[0] = 1;
      output.setRange(1, 33, key);
      output.setRange(33, output.length, proof);
      return output;
    } finally {
      plain.fillRange(0, plain.length, 0);
      key.fillRange(0, key.length, 0);
    }
  });
  UnlockedVault._(this._crypto, this._header, this._key);
  final VaultCrypto _crypto;
  VaultHeader _header;
  SecureKey? _key;
  SecureKey get _activeKey => _key ?? _fail();

  VaultHeader get header {
    _activeKey;
    return _header;
  }

  /// Established native constant-time comparison; exposes neither key.
  bool hasSameVaultKey(UnlockedVault other) => _guard(() {
    if (_header.vaultId != other._header.vaultId) return false;
    return _activeKey.runUnlockedSync(
      (a) =>
          other._activeKey.runUnlockedSync((b) => _crypto._sodium.memcmp(a, b)),
    );
  });

  EncryptedRecord sealRecord(
    String recordId,
    String type,
    Uint8List plaintext,
  ) => _guard(() {
    _id(recordId);
    _type(type);
    if (plaintext.length > 1048576) _fail();
    final context = _aad([
      'NULL',
      1,
      'record',
      _header.vaultId,
      recordId,
      type,
    ]);
    return EncryptedRecord._(
      _header.vaultId,
      recordId,
      type,
      _crypto._seal(_activeKey, plaintext, context),
    );
  });

  Uint8List openRecord(
    EncryptedRecord record,
    String expectedId,
    String expectedType,
  ) => _guard(() {
    if (record.vaultId != _header.vaultId ||
        record.recordId != expectedId ||
        record.type != expectedType) {
      _fail();
    }
    return _crypto._open(_activeKey, record._box, record._context);
  });

  Future<VaultHeader> changePassword(
    VaultHeader current,
    Uint8List password,
  ) async {
    _activeKey;
    if (current.encode() != _header.encode()) _fail();
    final config = _crypto._newConfig();
    final wrapping = await _crypto._passwordKey(password, config);
    try {
      return _guard<VaultHeader>(() {
        if (current.encode() != _header.encode()) _fail();
        final context = VaultHeader._(
          current.vaultId,
          config,
          current.password,
          current.recovery,
        );
        final box = _activeKey.runUnlockedSync(
          (key) => _crypto._seal(wrapping, key, context._passwordAad),
        );
        return _header = VaultHeader._(
          current.vaultId,
          config,
          box,
          current.recovery,
        );
      });
    } finally {
      wrapping.dispose();
    }
  }

  void dispose() {
    _key?.dispose();
    _key = null;
  }
}
