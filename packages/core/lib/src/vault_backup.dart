import 'dart:convert';
import 'dart:typed_data';

import 'package:sodium/sodium_sumo.dart';

import 'local_vault.dart';
import 'vault_crypto.dart';

final class VaultBackupException implements Exception {
  const VaultBackupException();
  @override
  String toString() => 'Backup could not be authenticated or restored.';
}

final class VaultBackupSnapshot {
  VaultBackupSnapshot._(this._items);
  final List<VaultItem> _items;
  bool _disposed = false;
  List<VaultItem> get items {
    if (_disposed) throw const VaultBackupException();
    return List.unmodifiable(_items);
  }

  void dispose() {
    _disposed = true;
    _items.clear();
  }
}

/// Password-independent export using the existing authenticated record format.
/// Password buffers are consumed; callers must clear returned archive buffers.
abstract final class VaultBackup {
  static const maximumBytes = 64 * 1024 * 1024;
  static const _manifestId = 'backup-manifest';
  static Future<Uint8List> encode(
    List<VaultItem> items,
    Uint8List password, {
    bool Function()? isActive,
  }) async {
    CreatedVault? created;
    try {
      LocalVault.validateItems(items);
      final sodium = await SodiumSumoInit.init();
      final crypto = await VaultCrypto.initialize();
      created = await crypto.createVault(
        base64UrlEncode(sodium.randombytes.buf(16)).replaceAll('=', ''),
        password,
      );
      if (isActive?.call() == false) throw const VaultBackupException();
      final records = <Map<String, dynamic>>[];
      final identities = <Map<String, String>>[];
      var totalBytes = 0;
      for (final item in items) {
        final plaintext = item.encodePayload();
        try {
          final record = created.unlocked
              .sealRecord(item.id, item.type, plaintext)
              .encode();
          totalBytes += record.length;
          if (totalBytes > maximumBytes) throw const VaultBackupException();
          records.add(jsonDecode(record) as Map<String, dynamic>);
          identities.add({'id': item.id, 'type': item.type});
        } finally {
          plaintext.fillRange(0, plaintext.length, 0);
        }
      }
      final plaintext = Uint8List.fromList(
        utf8.encode(jsonEncode({'v': 1, 'records': identities})),
      );
      late EncryptedRecord manifest;
      try {
        manifest = created.unlocked.sealRecord(_manifestId, 'note', plaintext);
      } finally {
        plaintext.fillRange(0, plaintext.length, 0);
      }
      if (isActive?.call() == false) throw const VaultBackupException();
      final output = Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'format': 'NULL-BACKUP',
            'version': 1,
            'header': jsonDecode(created.header.encode()),
            'manifest': jsonDecode(manifest.encode()),
            'records': records,
          }),
        ),
      );
      if (output.length > maximumBytes) throw const VaultBackupException();
      return output;
    } catch (_) {
      throw const VaultBackupException();
    } finally {
      password.fillRange(0, password.length, 0);
      created?.unlocked.dispose();
      created?.recoveryKey.dispose();
    }
  }

  static Future<VaultBackupSnapshot> decode(
    Uint8List archive,
    Uint8List password, {
    bool Function()? isActive,
  }) async {
    UnlockedVault? unlocked;
    final items = <VaultItem>[];
    try {
      if (archive.length > maximumBytes) throw const VaultBackupException();
      final data = jsonDecode(utf8.decode(archive));
      if (data is! Map<String, dynamic> ||
          data.length != 5 ||
          data['format'] != 'NULL-BACKUP' ||
          data['version'] is! int ||
          data['version'] != 1 ||
          data['records'] is! List ||
          (data['records'] as List).length > 10000)
        throw const VaultBackupException();
      final header = VaultHeader.decode(jsonEncode(data['header']));
      final crypto = await VaultCrypto.initialize();
      unlocked = await crypto.unlock(header, password);
      if (isActive?.call() == false) throw const VaultBackupException();
      final manifestRecord = EncryptedRecord.decode(
        jsonEncode(data['manifest']),
      );
      final manifestBytes = unlocked.openRecord(
        manifestRecord,
        _manifestId,
        'note',
      );
      late List<dynamic> expected;
      try {
        final manifest = jsonDecode(utf8.decode(manifestBytes));
        if (manifest is! Map<String, dynamic> ||
            manifest.length != 2 ||
            manifest['v'] is! int ||
            manifest['v'] != 1 ||
            manifest['records'] is! List)
          throw const VaultBackupException();
        expected = manifest['records'] as List;
      } finally {
        manifestBytes.fillRange(0, manifestBytes.length, 0);
      }
      final records = data['records'] as List;
      if (expected.length != records.length) throw const VaultBackupException();
      for (var i = 0; i < records.length; i++) {
        final identity = expected[i];
        if (identity is! Map<String, dynamic> ||
            identity.length != 2 ||
            identity['id'] is! String ||
            identity['type'] is! String)
          throw const VaultBackupException();
        final record = EncryptedRecord.decode(jsonEncode(records[i]));
        final plaintext = unlocked.openRecord(
          record,
          identity['id'] as String,
          identity['type'] as String,
        );
        try {
          items.add(
            VaultItem.decodePayload(record.recordId, record.type, plaintext),
          );
        } finally {
          plaintext.fillRange(0, plaintext.length, 0);
        }
      }
      LocalVault.validateItems(items);
      if (isActive?.call() == false) throw const VaultBackupException();
      return VaultBackupSnapshot._(items);
    } catch (_) {
      items.clear();
      throw const VaultBackupException();
    } finally {
      password.fillRange(0, password.length, 0);
      unlocked?.dispose();
    }
  }
}
