import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:sodium/sodium_sumo.dart';

import 'local_vault_database.dart';
import 'vault_crypto.dart';
import 'vault_tools.dart';

part 'vault_sync_storage.dart';
part 'autofill_policy.dart';

final class VaultStorageException implements Exception {
  const VaultStorageException();
  @override
  String toString() => 'Vault storage operation could not finish.';
}

final class VaultLockedException implements Exception {
  const VaultLockedException();
  @override
  String toString() => 'The vault is locked.';
}

final class VaultChangedException implements Exception {
  const VaultChangedException();
  @override
  String toString() => 'The vault changed in another window. Unlock it again.';
}

final class VaultDataException implements Exception {
  const VaultDataException();
  @override
  String toString() => 'Vault item could not be read or saved.';
}

void _identifier(String value) {
  if (value.isEmpty ||
      value.length > 128 ||
      RegExp('[^a-zA-Z0-9_-]').hasMatch(value)) {
    throw const VaultDataException();
  }
}

const _recordTypes = {'login', 'note', 'apiKey', 'sshKey', 'folder'};
const _fieldNames = {
  'username',
  'password',
  'website',
  'note',
  'apiKey',
  'privateKey',
  'publicKey',
  'passphrase',
  'totp',
};
const _unchanged = Object();

/// Encrypted annotation, replicated with the record rather than its title.
final class VaultReview {
  VaultReview({
    required this.originalId,
    this.localDeleted = false,
    this.kind = 'versions',
  }) {
    _identifier(originalId);
    if (!{'versions', 'folderRepair'}.contains(kind)) {
      throw const VaultDataException();
    }
  }
  final String originalId, kind;
  final bool localDeleted;
  Map<String, Object> toJson() => {
    'originalId': originalId,
    'localDeleted': localDeleted,
    'kind': kind,
  };
  factory VaultReview.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value.length != 3 ||
        value['originalId'] is! String ||
        value['localDeleted'] is! bool ||
        value['kind'] is! String) {
      throw const VaultDataException();
    }
    return VaultReview(
      originalId: value['originalId'] as String,
      localDeleted: value['localDeleted'] as bool,
      kind: value['kind'] as String,
    );
  }
}

/// Secret-bearing strings belong to the unlocked caller; never log this payload.
final class VaultItem {
  VaultItem({
    required this.id,
    required this.type,
    required this.title,
    Map<String, String> fields = const {},
    this.folderId,
    List<String> tags = const [],
    this.favourite = false,
    this.review,
    this.autofill,
  }) : fields = Map.unmodifiable(fields),
       tags = List.unmodifiable(tags) {
    _identifier(id);
    if (!_recordTypes.contains(type) ||
        title.trim().isEmpty ||
        title.length > 256 ||
        fields.keys.any((key) => !_fieldNames.contains(key)) ||
        fields.values.any((value) => value.length > 262144) ||
        tags.length > 32 ||
        tags.any((tag) => tag.isEmpty || tag.length > 64) ||
        (type == 'folder' && fields.isNotEmpty)) {
      throw const VaultDataException();
    }
    if (folderId != null) _identifier(folderId!);
    if ((fields['totp'] ?? '').isNotEmpty) {
      try {
        if (type != 'login') throw const VaultDataException();
        TotpConfig.parse(fields['totp']!);
      } catch (_) {
        throw const VaultDataException();
      }
    }
  }
  final String id;
  final String type;
  final String title;
  final Map<String, String> fields;
  final String? folderId;
  final List<String> tags;
  final bool favourite;
  final VaultReview? review;
  final AutofillPolicy? autofill;

  VaultItem copyWith({
    String? title,
    Map<String, String>? fields,
    Object? folderId = _unchanged,
    List<String>? tags,
    bool? favourite,
    Object? review = _unchanged,
    Object? autofill = _unchanged,
  }) => VaultItem(
    id: id,
    type: type,
    title: title ?? this.title,
    fields: fields ?? this.fields,
    folderId: identical(folderId, _unchanged)
        ? this.folderId
        : folderId as String?,
    tags: tags ?? this.tags,
    favourite: favourite ?? this.favourite,
    review: identical(review, _unchanged)
        ? this.review
        : review as VaultReview?,
    autofill: identical(autofill, _unchanged)
        ? this.autofill
        : autofill as AutofillPolicy?,
  );

  Uint8List encodePayload() => Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'v': autofill != null
            ? 3
            : review == null
            ? 1
            : 2,
        if (review != null || autofill != null) 'review': review?.toJson(),
        if (autofill != null) 'autofill': autofill!.toJson(),
        'title': title,
        'fields': fields,
        'folderId': folderId,
        'tags': tags,
        'favourite': favourite,
      }),
    ),
  );

  factory VaultItem.decodePayload(String id, String type, Uint8List plaintext) {
    try {
      final value = jsonDecode(utf8.decode(plaintext));
      final keys = {
        'v',
        'title',
        'fields',
        'folderId',
        'tags',
        'favourite',
        if (value is Map && {2, 3}.contains(value['v'])) 'review',
        if (value is Map && value['v'] == 3) 'autofill',
      };
      if (value is! Map<String, dynamic> ||
          value.length != keys.length ||
          !keys.every(value.containsKey) ||
          value['v'] is! int ||
          !{1, 2, 3}.contains(value['v']) ||
          value['title'] is! String ||
          value['fields'] is! Map<String, dynamic> ||
          value['tags'] is! List ||
          value['favourite'] is! bool ||
          (value['folderId'] != null && value['folderId'] is! String)) {
        throw const VaultDataException();
      }
      return VaultItem(
        id: id,
        type: type,
        title: value['title'] as String,
        fields: Map<String, String>.from(value['fields'] as Map),
        folderId: value['folderId'] as String?,
        tags: List<String>.from(value['tags'] as List),
        favourite: value['favourite'] as bool,
        review: value['v'] == 2 || (value['v'] == 3 && value['review'] != null)
            ? VaultReview.fromJson(value['review'])
            : null,
        autofill: value['v'] == 3
            ? AutofillPolicy.fromJson(value['autofill'])
            : null,
      );
    } catch (_) {
      throw const VaultDataException();
    }
  }
}

final class PendingLocalChange {
  PendingLocalChange._(
    this.operationId,
    this.recordId,
    this.envelope,
    this.revision,
    this.deleted,
  );
  final String operationId;
  final String recordId;
  final String envelope;
  final int revision;
  final bool deleted;
}

/// Owns its database and session. All pending changes remain encrypted on disk.
final class LocalVault {
  LocalVault._(this._database, this._crypto, this._sodium);
  final LocalVaultDatabase _database;
  final VaultCrypto _crypto;
  final SodiumSumo _sodium;
  LocalVaultSession? _session;
  bool _closed = false;
  bool _unlocking = false;
  int _epoch = 0;
  Future<void> _writes = Future.value();

  static Future<LocalVault> open(File file) async {
    await file.parent.create(recursive: true);
    return openDatabase(LocalVaultDatabase.forFile(file));
  }

  static Future<LocalVault> openDatabase(LocalVaultDatabase database) async {
    try {
      return LocalVault._(
        database,
        await VaultCrypto.initialize(),
        await SodiumSumoInit.init(),
      );
    } catch (_) {
      await database.close();
      rethrow;
    }
  }

  bool get isLocked => _session == null;
  bool get isUnlocking => _unlocking;
  void _available() {
    if (_closed) throw const VaultStorageException();
  }

  String _newId() =>
      base64UrlEncode(_sodium.randombytes.buf(16)).replaceAll('=', '');

  Future<T> _serial<T>(Future<T> Function() action) {
    final operation = _writes.then((_) async {
      try {
        _available();
        return await action();
      } on VaultLockedException {
        rethrow;
      } on VaultDataException {
        rethrow;
      } on VaultCryptoException {
        rethrow;
      } on VaultChangedException {
        rethrow;
      } on VaultSyncException {
        rethrow;
      } catch (_) {
        throw const VaultStorageException();
      }
    });
    _writes = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  Future<bool> get exists async {
    _available();
    try {
      return await _database
              .select(_database.localVaultHeaders)
              .getSingleOrNull() !=
          null;
    } catch (_) {
      throw const VaultStorageException();
    }
  }

  /// Call only after the user has confirmed the separately prepared recovery kit.
  Future<void> initialize(VaultHeader header) => _serial(
    () => _database.transaction(() async {
      if (await exists) throw const VaultStorageException();
      await _database
          .into(_database.localVaultHeaders)
          .insert(
            LocalVaultHeadersCompanion.insert(
              id: const Value(1),
              header: header.encode(),
            ),
          );
    }),
  );

  static void validateItems(List<VaultItem> items) {
    if (items.length > 10000) throw const VaultDataException();
    final values = {for (final item in items) item.id: item};
    if (values.length != items.length) throw const VaultDataException();
    _validateTree(values);
  }

  /// Install an authenticated snapshot into a never-initialized destination.
  Future<void> initializeCreated(CreatedVault created, List<VaultItem> items) {
    final epoch = _epoch;
    final snapshot = items.toList();
    return _serial(() async {
      if (epoch != _epoch) throw const VaultLockedException();
      validateItems(snapshot);
      final records = <EncryptedRecord>[];
      for (final item in snapshot) {
        final payload = item.encodePayload();
        try {
          records.add(created.unlocked.sealRecord(item.id, item.type, payload));
        } finally {
          payload.fillRange(0, payload.length, 0);
        }
      }
      await _database.transaction(() async {
        if (epoch != _epoch) throw const VaultLockedException();
        if (await exists) throw const VaultStorageException();
        await _database
            .into(_database.localVaultHeaders)
            .insert(
              LocalVaultHeadersCompanion.insert(
                id: const Value(1),
                header: created.header.encode(),
              ),
            );
        for (final record in records) {
          final envelope = record.encode();
          await _database
              .into(_database.localVaultRecords)
              .insert(
                LocalVaultRecordsCompanion.insert(
                  id: record.recordId,
                  envelope: envelope,
                  revision: 1,
                ),
              );
          await _database
              .into(_database.localVaultOutbox)
              .insert(
                LocalVaultOutboxCompanion.insert(
                  operationId: _newId(),
                  recordId: record.recordId,
                  envelope: envelope,
                  revision: 1,
                  deleted: false,
                ),
              );
        }
      });
    }).whenComplete(snapshot.clear);
  }

  Future<VaultHeader> deviceUnlockHeader() => _serial(
    () async => VaultHeader.decode(
      (await _database.select(_database.localVaultHeaders).getSingle()).header,
    ),
  );
  Future<LocalVaultSession> unlock(Uint8List password) =>
      _unlockUsing((header) => _crypto.unlock(header, password));
  Future<LocalVaultSession> unlockDeviceCapsule(Uint8List capsule) async {
    try {
      return await _unlockUsing(
        (header) async => _crypto.unlockDeviceCapsule(header, capsule),
      );
    } finally {
      try {
        capsule.fillRange(0, capsule.length, 0);
      } on UnsupportedError {
        /* VM-owned transport view. */
      }
    }
  }

  Future<LocalVaultSession> _unlockUsing(
    Future<UnlockedVault> Function(VaultHeader) open,
  ) async {
    _available();
    if (_unlocking || _session != null) throw const VaultStorageException();
    final epoch = ++_epoch;
    _unlocking = true;
    UnlockedVault? unlocked;
    final cache = <String, VaultItem>{};
    try {
      final headerRow = await _database
          .select(_database.localVaultHeaders)
          .getSingle();
      if (_closed || epoch != _epoch) throw const VaultLockedException();
      unlocked = await open(VaultHeader.decode(headerRow.header));
      if (_closed || epoch != _epoch) throw const VaultLockedException();
      final snapshot = await _database.transaction(() async {
        final current = await _database
            .select(_database.localVaultHeaders)
            .getSingle();
        if (current.header != headerRow.header) {
          throw const VaultChangedException();
        }
        if (current.generation < 0) throw const VaultDataException();
        final records =
            await (_database.select(_database.localVaultRecords)
                  ..where((row) => row.deleted.equals(false))
                  ..limit(10001))
                .get();
        return (current.generation, records);
      });
      final rows = snapshot.$2;
      if (rows.length > 10000) throw const VaultDataException();
      for (final row in rows) {
        if (row.deleted) continue;
        final record = EncryptedRecord.decode(row.envelope);
        final plaintext = unlocked.openRecord(record, row.id, record.type);
        try {
          cache[row.id] = VaultItem.decodePayload(
            row.id,
            record.type,
            plaintext,
          );
        } finally {
          plaintext.fillRange(0, plaintext.length, 0);
        }
      }
      _validateTree(cache);
      if (_closed || epoch != _epoch) throw const VaultLockedException();
      final session = LocalVaultSession._(
        this,
        epoch,
        unlocked,
        cache,
        snapshot.$1,
      );
      _session = session;
      unlocked = null; // Ownership transferred to the active session.
      return session;
    } on VaultLockedException {
      rethrow;
    } on VaultCryptoException {
      rethrow;
    } on VaultDataException {
      rethrow;
    } on VaultChangedException {
      rethrow;
    } catch (_) {
      throw const VaultStorageException();
    } finally {
      unlocked?.dispose();
      if (_session == null) cache.clear();
      _unlocking = false;
    }
  }

  static void _validateTree(Map<String, VaultItem> items) {
    for (final item in items.values) {
      final seen = <String>{item.id};
      var parent = item.folderId;
      while (parent != null) {
        final folder = items[parent];
        if (!seen.add(parent) || folder == null || folder.type != 'folder') {
          throw const VaultDataException();
        }
        parent = folder.folderId;
      }
    }
  }

  Future<List<PendingLocalChange>> pendingChanges({int limit = 1000}) async {
    _available();
    if (limit < 1 || limit > 1000) throw const VaultDataException();
    try {
      final rows =
          await (_database.select(_database.localVaultOutbox)
                ..orderBy([(row) => OrderingTerm.asc(row.rowId)])
                ..limit(limit))
              .get();
      return List.unmodifiable(
        rows.map(
          (row) => PendingLocalChange._(
            row.operationId,
            row.recordId,
            row.envelope,
            row.revision,
            row.deleted,
          ),
        ),
      );
    } catch (_) {
      throw const VaultStorageException();
    }
  }

  void lock() {
    _epoch++;
    _session?._dispose();
    _session = null;
  }

  Future<void> close() async {
    if (_closed) return;
    lock();
    _closed = true;
    await _writes;
    await _database.close();
  }
}

final class LocalVaultSession {
  Uint8List createDeviceCapsule() {
    _active();
    return _key!.createDeviceCapsule();
  }

  LocalVaultSession._(
    this._owner,
    this._epoch,
    this._key,
    this._cache,
    this._generation,
  );
  final LocalVault _owner;
  final int _epoch;
  UnlockedVault? _key;
  final Map<String, VaultItem> _cache;
  int _generation;
  void _active() {
    if (_key == null ||
        _owner._closed ||
        _owner._epoch != _epoch ||
        !identical(_owner._session, this)) {
      throw const VaultLockedException();
    }
  }

  List<VaultItem> get items {
    _active();
    return List.unmodifiable(
      _cache.values.toList()..sort(
        (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      ),
    );
  }

  String newRecordId() {
    _active();
    return _owner._newId();
  }

  List<VaultItem> search(String query) {
    _active();
    final term = query.trim().toLowerCase();
    return items
        .where(
          (item) => [
            item.title,
            ...item.tags,
            item.fields['username'] ?? '',
            item.fields['website'] ?? '',
            item.fields['note'] ?? '',
          ].any((value) => value.toLowerCase().contains(term)),
        )
        .toList(growable: false);
  }

  Future<void> put(VaultItem item) => putAll([item]);

  Future<void> putAll(List<VaultItem> items) => _owner._serial(() async {
    _active();
    final changed = <String, VaultItem>{};
    for (final item in items) {
      if (changed.containsKey(item.id) ||
          (_cache[item.id] != null && _cache[item.id]!.type != item.type)) {
        throw const VaultDataException();
      }
      changed[item.id] = item;
    }
    final next = {..._cache, ...changed};
    if (next.length > 10000) throw const VaultDataException();
    LocalVault._validateTree(next);
    await _persist(changed, const {});
    _active();
    _cache.addAll(changed);
  });

  Future<void> remove(String id) => _owner._serial(() async {
    _active();
    _identifier(id);
    final item = _cache[id];
    if (item == null) return;
    final moved = <String, VaultItem>{};
    if (item.type == 'folder') {
      for (final child in _cache.values.where(
        (entry) => entry.folderId == id,
      )) {
        moved[child.id] = child.copyWith(folderId: null);
      }
    }
    await _persist(moved, {id});
    _active();
    _cache.remove(id);
    _cache.addAll(moved);
  });

  Future<void> _persist(
    Map<String, VaultItem> changed,
    Set<String> deleted,
  ) async {
    final encrypted = <String, String>{};
    for (final item in changed.values) {
      final plaintext = item.encodePayload();
      try {
        encrypted[item.id] = _key!
            .sealRecord(item.id, item.type, plaintext)
            .encode();
      } finally {
        plaintext.fillRange(0, plaintext.length, 0);
      }
    }
    final database = _owner._database;
    await database.transaction(() async {
      _active();
      final accepted =
          await (database.update(database.localVaultHeaders)..where(
                (row) => row.id.equals(1) & row.generation.equals(_generation),
              ))
              .write(
                LocalVaultHeadersCompanion(generation: Value(_generation + 1)),
              );
      if (accepted != 1) {
        _owner.lock();
        throw const VaultChangedException();
      }
      for (final id in {...changed.keys, ...deleted}) {
        final old = await (database.select(
          database.localVaultRecords,
        )..where((row) => row.id.equals(id))).getSingleOrNull();
        if (old?.deleted == true && changed.containsKey(id)) {
          throw const VaultDataException();
        }
        final revision = (old?.revision ?? 0) + 1;
        final envelope = encrypted[id] ?? old?.envelope;
        if (envelope == null) throw const VaultDataException();
        await database
            .into(database.localVaultRecords)
            .insertOnConflictUpdate(
              LocalVaultRecordsCompanion.insert(
                id: id,
                envelope: envelope,
                revision: revision,
                deleted: Value(deleted.contains(id)),
              ),
            );
        await database
            .into(database.localVaultOutbox)
            .insert(
              LocalVaultOutboxCompanion.insert(
                operationId: _owner._newId(),
                recordId: id,
                envelope: envelope,
                revision: revision,
                deleted: deleted.contains(id),
              ),
            );
      }
    });
    _active();
    _generation++;
  }

  void lock() {
    if (identical(_owner._session, this)) _owner.lock();
  }

  void _dispose() {
    _key?.dispose();
    _key = null;
    _cache.clear();
  }
}
