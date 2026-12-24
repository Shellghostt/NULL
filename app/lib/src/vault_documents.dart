import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart' as files;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:null_core/null_core.dart';

final class VaultDocument {
  const VaultDocument(this.handle, this.kind);
  final String handle;
  final String kind;
}

/// Retains only an opaque selected-document reference across Android picker lock.
class VaultDocuments extends ChangeNotifier {
  VaultDocuments({this.backupName = 'NULL-backup.nullbackup', bool? android})
    : _isAndroid = android ?? Platform.isAndroid;
  final String backupName;
  final bool _isAndroid;
  static const channel = MethodChannel('null/vault_documents');
  VaultDocument? pending;
  String? message;
  bool busy = false;
  bool _disposed = false;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> choose(String kind) async {
    if (busy || _disposed) return;
    busy = true;
    message = null;
    _notify();
    try {
      String? handle;
      if (_isAndroid) {
        handle = await channel.invokeMethod<String>('pickDocument', {
          'kind': kind,
        });
      } else {
        final file = await files.openFile(
          acceptedTypeGroups: [
            files.XTypeGroup(
              label: kind == 'csv' ? 'CSV import' : 'NULL encrypted backup',
              extensions: kind == 'csv' ? ['csv'] : ['nullbackup'],
            ),
          ],
        );
        handle = file?.path;
      }
      if (_disposed) return;
      if (handle != null) {
        pending = VaultDocument(handle, kind);
        message = kind == 'backup'
            ? 'Backup selected. Load it from Restore backup.'
            : 'CSV selected. Load it from Data tools while NULL is unlocked.';
      } else {
        message = 'File selection cancelled.';
      }
    } catch (_) {
      message = 'Could not select a document.';
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<Uint8List> read(VaultDocument document) async {
    final limit = document.kind == 'csv'
        ? VaultCsv.maximumBytes
        : VaultBackup.maximumBytes;
    if (_isAndroid) {
      final data = await channel.invokeMethod<Uint8List>('readDocument', {
        'uri': document.handle,
        'maximumBytes': limit,
      });
      if (data == null || data.length > limit) {
        throw const VaultImportException();
      }
      // Platform message buffers can be read-only views. Own a mutable copy.
      return Uint8List.fromList(data);
    }
    final file = File(document.handle);
    if (await file.length() > limit) throw const VaultImportException();
    final builder = BytesBuilder(copy: false);
    await for (final chunk in file.openRead(0, limit + 1)) {
      if (builder.length + chunk.length > limit) {
        throw const VaultImportException();
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  Future<void> saveBackup(Uint8List archive) async {
    if (busy || _disposed) return;
    busy = true;
    message = null;
    _notify();
    try {
      bool saved;
      if (_isAndroid) {
        saved =
            await channel.invokeMethod<bool>('saveBackup', {
              'bytes': archive,
              'name': backupName,
            }) ==
            true;
      } else {
        final location = await files.getSaveLocation(
          suggestedName: backupName,
          acceptedTypeGroups: const [
            files.XTypeGroup(
              label: 'NULL encrypted backup',
              extensions: ['nullbackup'],
            ),
          ],
        );
        saved = location != null;
        if (location != null) {
          await writeEncryptedFile(location.path, archive);
        }
      }
      message = saved ? 'Encrypted backup saved.' : 'Backup export cancelled.';
    } catch (_) {
      message = 'Could not save the encrypted backup. An incomplete encrypted file may remain; keep your previous backups.';
    } finally {
      busy = false;
      _notify();
    }
  }

  /// Stage ciphertext beside the destination and replace it only after flush.
  static Future<void> writeEncryptedFile(
    String path,
    Uint8List archive, {
    Future<void> Function(File, Uint8List)? stageWriter,
  }) async {
    final destination = File(path);
    final temporary = await destination.parent.createTemp(
      '.null-encrypted-export-',
    );
    final staged = File('${temporary.path}/backup.nullbackup');
    try {
      if (stageWriter != null) {
        await stageWriter(staged, archive);
      } else {
        final file = await staged.open(mode: FileMode.write);
        try {
          await file.writeFrom(archive);
          await file.flush();
        } finally {
          await file.close();
        }
      }
      await staged.rename(destination.path);
    } finally {
      if (await staged.exists()) await staged.delete();
      await temporary.delete();
    }
  }

  void clear() {
    pending = null;
    message = null;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    pending = null;
    super.dispose();
  }
}
