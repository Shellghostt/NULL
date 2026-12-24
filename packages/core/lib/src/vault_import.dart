import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';

import 'local_vault.dart';
import 'vault_tools.dart';

final class VaultImportException implements Exception {
  const VaultImportException();
  @override
  String toString() => 'CSV could not be imported. Check its format and size.';
}

final class VaultCsvRow {
  VaultCsvRow._(
    this.title,
    this.type,
    this.fields,
    this.folder,
    this.favourite,
    this.duplicate,
  ) : selected = !duplicate;
  final String title;
  final String type;
  final Map<String, String> fields;
  final String folder;
  final bool favourite;
  final bool duplicate;
  bool selected;
}

final class VaultCsvPreview {
  VaultCsvPreview._(this.format, this._rows, this.rejectedCount);
  final String format;
  final List<VaultCsvRow> _rows;
  final int rejectedCount;
  bool _disposed = false;
  List<VaultCsvRow> get rows {
    if (_disposed) throw const VaultImportException();
    return List.unmodifiable(_rows);
  }

  int get duplicateCount => rows.where((row) => row.duplicate).length;
  List<VaultCsvRow> get selectedRows =>
      rows.where((row) => row.selected).toList(growable: false);
  List<VaultItem> materialize(LocalVaultSession session) {
    final folders = <String, String>{
      for (final item in session.items)
        if (item.type == 'folder' && item.folderId == null) item.title: item.id,
    };
    final items = <VaultItem>[];
    for (final row in selectedRows) {
      String? folderId;
      if (row.folder.isNotEmpty) {
        folderId = folders[row.folder];
        if (folderId == null) {
          folderId = session.newRecordId();
          folders[row.folder] = folderId;
          items.add(VaultItem(id: folderId, type: 'folder', title: row.folder));
        }
      }
      items.add(
        VaultItem(
          id: session.newRecordId(),
          type: row.type,
          title: row.title,
          fields: row.fields,
          folderId: folderId,
          favourite: row.favourite,
        ),
      );
    }
    return items;
  }

  void dispose() {
    _disposed = true;
    _rows.clear();
  }
}

abstract final class VaultCsv {
  static const maximumBytes = 8 * 1024 * 1024;
  static String _signature(
    String type,
    String title,
    Map<String, String> fields,
    String folder,
    bool favourite,
    List<String> tags,
  ) {
    final keys = fields.keys.toList()..sort();
    return jsonEncode([
      type,
      title,
      {for (final key in keys) key: fields[key]},
      folder,
      favourite,
      tags,
    ]);
  }

  /// Consumes the input buffer. Source CSV files remain sensitive and unchanged.
  static VaultCsvPreview preview(
    Uint8List bytes, {
    List<VaultItem> existing = const [],
  }) {
    try {
      if (bytes.length > maximumBytes) throw const VaultImportException();
      var input = utf8.decode(bytes);
      if (input.startsWith('\ufeff')) input = input.substring(1);
      _validateCsv(input);
      final matrix = Csv(autoDetect: false).decode(input);
      if (matrix.isEmpty || matrix.length > 5001)
        throw const VaultImportException();
      final headers = matrix.first
          .map((value) => value.toString().trim().toLowerCase())
          .toList();
      if (headers.toSet().length != headers.length)
        throw const VaultImportException();
      const chrome = {'name', 'url', 'username', 'password'};
      const bitwarden = {
        'type',
        'name',
        'notes',
        'login_uri',
        'login_username',
        'login_password',
        'login_totp',
      };
      final isBitwarden = bitwarden.every(headers.contains);
      if (!isBitwarden && !chrome.every(headers.contains))
        throw const VaultImportException();
      final supported = isBitwarden
          ? {...bitwarden, 'folder', 'favorite', 'fields', 'reprompt'}
          : {...chrome, 'note'};
      final existingById = {for (final item in existing) item.id: item};
      final signatures = <String>{};
      for (final item in existing.where((item) => item.type != 'folder')) {
        final parent = existingById[item.folderId];
        // CSV folders are flat; nested local items are never conflated with them.
        final folder = parent == null
            ? ''
            : parent.folderId == null
            ? parent.title
            : '\u0000nested';
        signatures.add(
          _signature(
            item.type,
            item.title,
            item.fields,
            folder,
            item.favourite,
            item.tags,
          ),
        );
      }
      final rows = <VaultCsvRow>[];
      var rejected = 0;
      for (final values in matrix.skip(1)) {
        if (values.every((value) => value.toString().isEmpty)) continue;
        try {
          if (values.length != headers.length)
            throw const VaultImportException();
          final data = {
            for (var i = 0; i < headers.length; i++)
              headers[i]: values[i].toString(),
          };
          if (data.entries.any(
            (entry) => !supported.contains(entry.key) && entry.value.isNotEmpty,
          ))
            throw const VaultImportException();
          if (isBitwarden &&
              ((data['fields'] ?? '').isNotEmpty ||
                  !const {'', '0'}.contains(data['reprompt'] ?? '')))
            throw const VaultImportException();
          final kind = isBitwarden ? data['type']! : 'login';
          if (!const {'login', 'note'}.contains(kind))
            throw const VaultImportException();
          final fields = <String, String>{};
          void take(String target, String source) {
            if ((data[source] ?? '').isNotEmpty) fields[target] = data[source]!;
          }

          if (kind == 'login') {
            take('username', isBitwarden ? 'login_username' : 'username');
            take('password', isBitwarden ? 'login_password' : 'password');
            take('website', isBitwarden ? 'login_uri' : 'url');
            if (isBitwarden && (data['login_totp'] ?? '').isNotEmpty) {
              TotpConfig.parse(data['login_totp']!);
              take('totp', 'login_totp');
            }
          } else if ([
            'login_uri',
            'login_username',
            'login_password',
            'login_totp',
          ].any((key) => (data[key] ?? '').isNotEmpty)) {
            throw const VaultImportException();
          }
          take('note', isBitwarden ? 'notes' : 'note');
          final title = data['name']!.trim();
          final folder = isBitwarden ? (data['folder'] ?? '') : '';
          final flag = (data['favorite'] ?? '').toLowerCase();
          if (!const {'', '0', '1', 'false', 'true'}.contains(flag) ||
              folder.length > 256)
            throw const VaultImportException();
          final favourite = flag == '1' || flag == 'true';
          final item = VaultItem(
            id: 'preview',
            type: kind,
            title: title,
            fields: fields,
            favourite: favourite,
          );
          final payload = item.encodePayload();
          try {
            if (payload.length > 1048576) throw const VaultImportException();
          } finally {
            payload.fillRange(0, payload.length, 0);
          }
          final signature = _signature(
            item.type,
            item.title,
            item.fields,
            folder,
            favourite,
            const [],
          );
          final duplicate = !signatures.add(signature);
          rows.add(
            VaultCsvRow._(
              title,
              kind,
              Map.unmodifiable(fields),
              folder,
              favourite,
              duplicate,
            ),
          );
        } catch (_) {
          rejected++;
        }
      }
      return VaultCsvPreview._(
        isBitwarden ? 'Bitwarden' : 'Chrome',
        rows,
        rejected,
      );
    } catch (_) {
      throw const VaultImportException();
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  // Strict syntax/shape gate before the package's deliberately forgiving parser.
  static void _validateCsv(String input) {
    var quoted = false;
    var closed = false;
    var start = true;
    var columns = 1;
    var rows = 1;
    for (var i = 0; i < input.length; i++) {
      final c = input.codeUnitAt(i);
      if (c == 0) throw const VaultImportException();
      if (quoted) {
        if (c == 34) {
          if (i + 1 < input.length && input.codeUnitAt(i + 1) == 34) {
            i++;
          } else {
            quoted = false;
            closed = true;
          }
        }
        continue;
      }
      if (c == 44) {
        columns++;
        start = true;
        closed = false;
      } else if (c == 10 || c == 13) {
        if (c == 13 && i + 1 < input.length && input.codeUnitAt(i + 1) == 10)
          i++;
        rows++;
        columns = 1;
        start = true;
        closed = false;
      } else if (c == 34 && start) {
        quoted = true;
        start = false;
      } else {
        if (closed || c == 34) throw const VaultImportException();
        start = false;
      }
      if (columns > 32 || rows > 5002) throw const VaultImportException();
    }
    if (quoted) throw const VaultImportException();
  }
}
