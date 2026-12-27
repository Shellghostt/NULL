part of 'local_vault.dart';

enum SyncIssue {
  offline,
  authentication,
  protocol,
  changed,
  rateLimited,
  quota,
  paused,
}

enum SyncResolution { keepBoth, keepCloud, keepLocal }

final class VaultSyncException implements Exception {
  const VaultSyncException(this.issue, {this.retryAt});
  final SyncIssue issue;
  final DateTime? retryAt;
  @override
  String toString() => switch (issue) {
    SyncIssue.authentication =>
      'Sign in again to sync. Your local edits are safe.',
    SyncIssue.protocol =>
      'The server response could not be verified. Your local edits are safe.',
    SyncIssue.changed =>
      'The sync connection changed. Reconnect before syncing.',
    SyncIssue.rateLimited =>
      'Sync is waiting for the free-tier request budget.',
    SyncIssue.quota =>
      'Cloud storage is full. Your local edits remain on this device.',
    SyncIssue.paused => 'Sync paused. Your local edits are safe.',
    SyncIssue.offline =>
      'Could not reach the sync server. Your local edits are safe.',
  };
}

Uri validateSyncOrigin(Uri origin) {
  if (origin.scheme != 'https' ||
      origin.host.isEmpty ||
      origin.userInfo.isNotEmpty ||
      origin.hasQuery ||
      origin.hasFragment ||
      (origin.path.isNotEmpty && origin.path != '/')) {
    throw const VaultSyncException(SyncIssue.protocol);
  }
  return Uri(
    scheme: 'https',
    host: origin.host,
    port: origin.hasPort ? origin.port : null,
  );
}

final class SyncState {
  SyncState._(Map<String, Object?> row)
    : origin = Uri.parse(row['origin'] as String),
      deviceId = row['device_id'] as String,
      generation = row['generation'] as String,
      binding = row['binding'] as int,
      cursor = row['cursor'] as int,
      pullCursor = row['pull_cursor'] as int,
      pullUntil = row['pull_until'] as int?,
      credentialGeneration = row['credential_generation'] as int,
      headerRevision = row['header_revision'] as int,
      fullReconcile = row['full_reconcile'] == 1,
      retryAt = DateTime.fromMillisecondsSinceEpoch(
        row['retry_at'] as int,
        isUtc: true,
      ),
      retryCount = row['retry_count'] as int;
  final Uri origin;
  final String deviceId, generation;
  final int binding,
      cursor,
      pullCursor,
      credentialGeneration,
      headerRevision,
      retryCount;
  final int? pullUntil;
  final bool fullReconcile;
  final DateTime retryAt;
}

final class SyncFlight {
  SyncFlight._(Map<String, Object?> r)
    : operationId = r['operation_id'] as String,
      recordId = r['record_id'] as String,
      envelope = r['envelope'] as String,
      localRevision = r['local_revision'] as int,
      deleted = r['deleted'] == 1,
      baseRevision = r['base_revision'] as int,
      generation = r['generation'] as String,
      binding = r['binding'] as int,
      nextChunk = r['next_chunk'] as int;
  final String operationId, recordId, envelope, generation;
  final int localRevision, baseRevision, binding, nextChunk;
  final bool deleted;
}

final class SyncRecord {
  SyncRecord({
    required this.record,
    required this.revision,
    required this.sequence,
    required this.deleted,
  }) {
    if (revision < 1 || sequence < 1) {
      throw const VaultSyncException(SyncIssue.protocol);
    }
  }
  final EncryptedRecord record;
  final int revision, sequence;
  final bool deleted;
  String get id => record.recordId;
}

final class SyncConflict {
  SyncConflict._(VaultItem item)
    : id = item.id,
      originalId = item.review!.originalId,
      copyId = item.review!.kind == 'versions' ? item.id : null,
      localDeleted = item.review!.localDeleted,
      kind = item.review!.kind;

  final String id, originalId, kind;
  final String? copyId;
  final bool localDeleted;
}

Future<List<Map<String, Object?>>> _syncRows(
  LocalVaultDatabase db,
  String sql, [
  List<Object?> args = const [],
]) async => [
  for (final row
      in await db
          .customSelect(
            sql,
            variables: [
              for (final v in args)
                if (v is int)
                  Variable<int>(v)
                else
                  Variable<String>(v as String?),
            ],
          )
          .get())
    row.data,
];
Future<Map<String, Object?>?> _syncOne(
  LocalVaultDatabase db,
  String sql, [
  List<Object?> args = const [],
]) async => (await _syncRows(db, sql, args)).firstOrNull;

extension LocalVaultSync on LocalVault {
  Future<String> _deviceId() async {
    final row = await _syncOne(
      _database,
      'SELECT device_id FROM local_sync_device WHERE id=1',
    );
    if (row != null) return row['device_id'] as String;
    final id = _newId();
    await _database.customStatement(
      'INSERT INTO local_sync_device(id,device_id) VALUES(1,?)',
      [id],
    );
    return id;
  }

  Future<String> syncDeviceId() => _serial(_deviceId);
  Future<LocalVaultSession> initializeRemote(
    UnlockedVault candidate,
    Uri origin, {
    required String generation,
    required int credentialGeneration,
    required int headerRevision,
    Map<String, Object?>? credentialIntent,
  }) async {
    var owned = true;
    final epoch = _epoch;
    try {
      return await _serial(() async {
        if (epoch != _epoch) throw const VaultLockedException();
        if (await exists) throw const VaultStorageException();
        final endpoint = validateSyncOrigin(origin);
        final id = await _deviceId();
        await _database.transaction(() async {
          if (epoch != _epoch) throw const VaultLockedException();
          await _database
              .into(_database.localVaultHeaders)
              .insert(
                LocalVaultHeadersCompanion.insert(
                  id: const Value(1),
                  header: candidate.header.encode(),
                ),
              );
          await _database.customStatement(
            'INSERT INTO local_sync_state(id,origin,device_id,generation,credential_generation,header_revision) VALUES(1,?,?,?,?,?)',
            [
              endpoint.toString(),
              id,
              generation,
              credentialGeneration,
              headerRevision,
            ],
          );
          if (credentialIntent != null) {
            final operation = credentialIntent['operation_id'] as String;
            final item = VaultItem(
              id: operation,
              type: 'apiKey',
              title: 'Pending credential update',
              fields: {'apiKey': jsonEncode(credentialIntent)},
            );
            final plain = item.encodePayload();
            try {
              final envelope = candidate
                  .sealRecord(operation, 'apiKey', plain)
                  .encode();
              await _database.customStatement(
                'INSERT INTO local_sync_intent(id,operation_id,envelope) VALUES(1,?,?)',
                [operation, envelope],
              );
            } finally {
              plain.fillRange(0, plain.length, 0);
            }
          }
        });
        if (epoch != _epoch) throw const VaultLockedException();
        final session = LocalVaultSession._(this, ++_epoch, candidate, {}, 0);
        _session = session;
        owned = false;
        return session;
      });
    } finally {
      if (owned) candidate.dispose();
    }
  }
}

extension LocalVaultSessionSync on LocalVaultSession {
  bool hasSyncKey(UnlockedVault candidate) {
    _active();
    return _key!.hasSameVaultKey(candidate);
  }

  VaultHeader get header {
    _active();
    return _key!.header;
  }

  bool get active {
    try {
      _active();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<T> _syncTx<T>(
    Future<T> Function() action, {
    bool records = false,
    void Function()? committed,
  }) => _owner._serial(() async {
    _active();
    final db = _owner._database;
    final value = await db.transaction(() async {
      _active();
      final row = await db.select(db.localVaultHeaders).getSingle();
      if (row.generation != _generation) {
        _owner.lock();
        throw const VaultChangedException();
      }
      if (records) {
        await (db.update(db.localVaultHeaders)
              ..where((r) => r.id.equals(1) & r.generation.equals(_generation)))
            .write(
              LocalVaultHeadersCompanion(generation: Value(_generation + 1)),
            );
      }
      return action();
    });
    if (records) _generation++;
    _active();
    committed?.call();
    return value;
  });
  Future<SyncState?> _state() async {
    final r = await _syncOne(
      _owner._database,
      'SELECT * FROM local_sync_state WHERE id=1',
    );
    return r == null ? null : SyncState._(r);
  }

  Future<SyncState> _bound([int? binding]) async {
    final state = await _state();
    if (state == null || (binding != null && state.binding != binding)) {
      throw const VaultSyncException(SyncIssue.changed);
    }
    return state;
  }

  Future<SyncState?> syncState() => _syncTx(_state);
  Future<SyncState> configureSync(Uri origin) => _syncTx(() async {
    final endpoint = validateSyncOrigin(origin).toString(),
        db = _owner._database;
    final current = await _state();
    if (current == null) {
      await db.customStatement(
        'INSERT INTO local_sync_state(id,origin,device_id) VALUES(1,?,?)',
        [endpoint, await _owner._deviceId()],
      );
    } else if (current.origin.toString() != endpoint) {
      await db.customStatement(
        "UPDATE local_sync_state SET origin=?,generation='',binding=binding+1,cursor=0,pull_cursor=0,pull_until=NULL,full_reconcile=1,retry_at=0,retry_count=0 WHERE id=1",
        [endpoint],
      );
      await db.customStatement('DELETE FROM local_sync_flight');
      await db.customStatement('DELETE FROM local_sync_inbox');
      await db.customStatement('DELETE FROM local_sync_downloads');
      await db.customStatement('DELETE FROM local_sync_chunks');
    }
    return _bound();
  });
  Future<SyncState> observeSyncServer(
    String generation,
    int credentials,
    int revision,
  ) => _syncTx(() async {
    _identifier(generation);
    if (credentials < 1 || revision < 1) {
      throw const VaultSyncException(SyncIssue.protocol);
    }
    final current = await _bound(), db = _owner._database;
    if (current.generation != generation) {
      await db.customStatement(
        'UPDATE local_sync_state SET generation=?,binding=binding+1,cursor=0,pull_cursor=0,pull_until=NULL,full_reconcile=1,credential_generation=?,header_revision=?,retry_at=0,retry_count=0 WHERE id=1',
        [generation, credentials, revision],
      );
      await db.customStatement('DELETE FROM local_sync_flight');
      await db.customStatement('DELETE FROM local_sync_inbox');
      await db.customStatement('DELETE FROM local_sync_downloads');
      await db.customStatement('DELETE FROM local_sync_chunks');
    } else {
      await db.customStatement(
        'UPDATE local_sync_state SET credential_generation=?,header_revision=? WHERE id=1',
        [credentials, revision],
      );
    }
    return _bound();
  });
  Future<SyncFlight?> claimSyncFlight({int? binding}) => _syncTx(() async {
    final state = await _bound(binding), db = _owner._database;
    final flight = await _syncOne(
      db,
      'SELECT * FROM local_sync_flight WHERE id=1',
    );
    if (flight != null) return SyncFlight._(flight);
    if (state.fullReconcile || state.generation.isEmpty) {
      throw const VaultSyncException(SyncIssue.changed);
    }
    final row = await _syncOne(
      db,
      'SELECT * FROM local_vault_outbox ORDER BY rowid LIMIT 1',
    );
    if (row == null) return null;
    final shadow = await _syncOne(
      db,
      'SELECT revision FROM local_sync_shadow WHERE id=? AND generation=?',
      [row['record_id'], state.generation],
    );
    await db.customStatement(
      'INSERT INTO local_sync_flight(id,operation_id,record_id,envelope,local_revision,deleted,base_revision,generation,binding) VALUES(1,?,?,?,?,?,?,?,?)',
      [
        row['operation_id'],
        row['record_id'],
        row['envelope'],
        row['revision'],
        row['deleted'],
        shadow?['revision'] ?? 0,
        state.generation,
        state.binding,
      ],
    );
    return SyncFlight._(
      (await _syncOne(db, 'SELECT * FROM local_sync_flight WHERE id=1'))!,
    );
  });
  Future<SyncFlight?> currentSyncFlight() => _syncTx(() async {
    final row = await _syncOne(
      _owner._database,
      'SELECT * FROM local_sync_flight WHERE id=1',
    );
    return row == null ? null : SyncFlight._(row);
  });
  Future<void> checkpointSyncFlight(String op, int next) => _syncTx(() async {
    if (next < 0 || next > 86) {
      throw const VaultSyncException(SyncIssue.protocol);
    }
    await _owner._database.customStatement(
      'UPDATE local_sync_flight SET next_chunk=? WHERE operation_id=? AND next_chunk<=?',
      [next, op, next],
    );
  });
  Future<void> resetSyncUpload(String op) => _syncTx(() async {
    await _owner._database.customStatement(
      'UPDATE local_sync_flight SET next_chunk=0 WHERE operation_id=?',
      [op],
    );
  });
  Future<void> _shadow(SyncRecord value, SyncState state) async =>
      _owner._database.customStatement(
        'INSERT OR REPLACE INTO local_sync_shadow(id,generation,revision,sequence,envelope,deleted) VALUES(?,?,?,?,?,?)',
        [
          value.id,
          state.generation,
          value.revision,
          value.sequence,
          value.record.encode(),
          value.deleted ? 1 : 0,
        ],
      );
  Future<void> acceptSyncFlight(
    String op, {
    required int revision,
    required int sequence,
  }) => _syncTx(() async {
    final db = _owner._database,
        row = await _syncOne(
          db,
          'SELECT * FROM local_sync_flight WHERE operation_id=?',
          [op],
        );
    if (row == null) return;
    final flight = SyncFlight._(row), state = await _bound(flight.binding);
    if (revision != flight.baseRevision + 1 ||
        sequence < 1 ||
        flight.generation != state.generation) {
      throw const VaultSyncException(SyncIssue.protocol);
    }
    await _shadow(
      SyncRecord(
        record: EncryptedRecord.decode(flight.envelope),
        revision: revision,
        sequence: sequence,
        deleted: flight.deleted,
      ),
      state,
    );
    await db.customStatement(
      'DELETE FROM local_vault_outbox WHERE operation_id=?',
      [op],
    );
    await db.customStatement(
      'DELETE FROM local_sync_flight WHERE operation_id=?',
      [op],
    );
  });
  VaultItem _decodeSync(SyncRecord value) {
    final plain = _key!.openRecord(value.record, value.id, value.record.type);
    try {
      return VaultItem.decodePayload(value.id, value.record.type, plain);
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
  }

  Future<void> stageSyncPage(
    List<SyncRecord> records, {
    required int until,
    required int cursor,
    required bool hasMore,
    int? binding,
  }) => _syncTx(() async {
    final state = await _bound(binding);
    if (until < 0 ||
        cursor < state.pullCursor ||
        cursor > until ||
        (state.pullUntil != null && state.pullUntil != until) ||
        records.length > 50) {
      throw const VaultSyncException(SyncIssue.protocol);
    }
    var last = state.pullCursor;
    for (final record in records) {
      if (record.sequence <= last || record.sequence > until) {
        throw const VaultSyncException(SyncIssue.protocol);
      }
      _decodeSync(record);
      last = record.sequence;
    }
    if (cursor != last ||
        hasMore != (cursor < until) ||
        (hasMore && records.isEmpty)) {
      throw const VaultSyncException(SyncIssue.protocol);
    }
    for (final record in records) {
      await _owner._database.customStatement(
        'INSERT INTO local_sync_inbox(sequence,id,revision,envelope,deleted) VALUES(?,?,?,?,?)',
        [
          record.sequence,
          record.id,
          record.revision,
          record.record.encode(),
          record.deleted ? 1 : 0,
        ],
      );
    }
    await _owner._database.customStatement(
      'UPDATE local_sync_state SET pull_cursor=?,pull_until=? WHERE id=1',
      [cursor, until],
    );
  });
  Future<void> _queue(
    String id,
    String envelope,
    int localRevision,
    bool deleted,
  ) async => _owner._database
      .into(_owner._database.localVaultOutbox)
      .insert(
        LocalVaultOutboxCompanion.insert(
          operationId: _owner._newId(),
          recordId: id,
          envelope: envelope,
          revision: localRevision,
          deleted: deleted,
        ),
      );
  Future<void> _saveSyncLocal(
    String id,
    String envelope,
    bool deleted, {
    bool queue = false,
  }) async {
    final db = _owner._database,
        old = await (db.select(
          db.localVaultRecords,
        )..where((r) => r.id.equals(id))).getSingleOrNull();
    final revision = (old?.revision ?? 0) + 1;
    await db
        .into(db.localVaultRecords)
        .insertOnConflictUpdate(
          LocalVaultRecordsCompanion.insert(
            id: id,
            envelope: envelope,
            revision: revision,
            deleted: Value(deleted),
          ),
        );
    if (queue) await _queue(id, envelope, revision, deleted);
  }

  String _sealSync(VaultItem item) {
    final plain = item.encodePayload();
    try {
      return _key!.sealRecord(item.id, item.type, plain).encode();
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
  }

  bool _sameItem(VaultItem a, VaultItem b) =>
      a.id == b.id &&
      a.type == b.type &&
      a.title == b.title &&
      a.folderId == b.folderId &&
      a.favourite == b.favourite &&
      a.tags.length == b.tags.length &&
      List.generate(
        a.tags.length,
        (i) => a.tags[i] == b.tags[i],
      ).every((v) => v) &&
      jsonEncode(a.review?.toJson()) == jsonEncode(b.review?.toJson()) &&
      jsonEncode(a.autofill?.toJson()) == jsonEncode(b.autofill?.toJson()) &&
      a.fields.length == b.fields.length &&
      a.fields.entries.every((e) => b.fields[e.key] == e.value);
  Future<void> _preserveConflict(
    String original,
    String envelope,
    bool deleted,
    Map<String, VaultItem> cache,
  ) async {
    final record = EncryptedRecord.decode(envelope);
    final old = _decodeSync(
      SyncRecord(record: record, revision: 1, sequence: 1, deleted: deleted),
    );
    final id = _owner._newId();
    final copy = VaultItem(
      id: id,
      type: old.type,
      title: old.title,
      review: VaultReview(originalId: original, localDeleted: deleted),
      autofill: old.autofill,
      fields: old.fields,
      folderId: old.folderId,
      tags: old.tags,
      favourite: old.favourite,
    );
    await _saveSyncLocal(id, _sealSync(copy), false, queue: true);
    cache[id] = copy;
  }

  Future<void> _mergeSyncRecord(
    SyncRecord incoming,
    SyncState state,
    Map<String, VaultItem> cache, {
    bool force = false,
  }) async {
    final db = _owner._database,
        shadow = await _syncOne(
          db,
          'SELECT * FROM local_sync_shadow WHERE id=?',
          [incoming.id],
        );
    if (!force &&
        shadow != null &&
        shadow['generation'] == state.generation &&
        (shadow['revision'] as int) >= incoming.revision) {
      if (shadow['revision'] == incoming.revision &&
          (shadow['envelope'] != incoming.record.encode() ||
              shadow['deleted'] != (incoming.deleted ? 1 : 0))) {
        throw const VaultSyncException(SyncIssue.protocol);
      }
      return;
    }
    final remote = _decodeSync(incoming);
    final local = await (db.select(
      db.localVaultRecords,
    )..where((r) => r.id.equals(incoming.id))).getSingleOrNull();
    if (local != null &&
        EncryptedRecord.decode(local.envelope).type != incoming.record.type) {
      throw const VaultSyncException(SyncIssue.protocol);
    }
    final pending = await _syncOne(
      db,
      'SELECT operation_id FROM local_vault_outbox WHERE record_id=? LIMIT 1',
      [incoming.id],
    );
    if (local != null && (pending != null || force)) {
      final wanted = _decodeSync(
        SyncRecord(
          record: EncryptedRecord.decode(local.envelope),
          revision: 1,
          sequence: 1,
          deleted: local.deleted,
        ),
      );
      if (local.deleted != incoming.deleted || !_sameItem(wanted, remote)) {
        await _preserveConflict(
          incoming.id,
          local.envelope,
          local.deleted,
          cache,
        );
      }
      await db.customStatement(
        'DELETE FROM local_vault_outbox WHERE record_id=?',
        [incoming.id],
      );
    }
    await _saveSyncLocal(
      incoming.id,
      incoming.record.encode(),
      incoming.deleted,
    );
    await _shadow(incoming, state);
    if (incoming.deleted) {
      cache.remove(incoming.id);
    } else {
      cache[incoming.id] = remote;
    }
  }

  Future<void> _repairSyncTree(Map<String, VaultItem> cache) async {
    final fixed = <String>{};
    for (final id in cache.keys.toList()..sort()) {
      final path = <String>[];
      var current = id;
      while (true) {
        final item = cache[current];
        if (item == null || item.folderId == null) break;
        final parent = cache[item.folderId];
        if (parent == null || parent.type != 'folder') {
          fixed.add(current);
          cache[current] = item.copyWith(folderId: null);
          break;
        }
        path.add(current);
        if (path.contains(item.folderId)) {
          final cycle = path.sublist(path.indexOf(item.folderId!))..sort();
          final cut = cycle.last;
          fixed.add(cut);
          cache[cut] = cache[cut]!.copyWith(folderId: null);
          break;
        }
        current = item.folderId!;
      }
    }
    for (final id in fixed) {
      cache[id] = cache[id]!.copyWith(
        review: VaultReview(originalId: id, kind: 'folderRepair'),
      );
      await _owner._database.customStatement(
        'DELETE FROM local_vault_outbox WHERE record_id=?',
        [id],
      );
      await _saveSyncLocal(id, _sealSync(cache[id]!), false, queue: true);
    }
    if (cache.length > 10000) throw const VaultDataException();
    LocalVault._validateTree(cache);
  }

  Future<void> applySyncInbox({int? binding}) async {
    final next = <String, VaultItem>{};
    await _syncTx(
      () async {
        next.addAll(_cache);
        final state = await _bound(binding), db = _owner._database;
        if (state.pullUntil == null || state.pullCursor != state.pullUntil) {
          throw const VaultSyncException(SyncIssue.protocol);
        }
        if (await _syncOne(db, 'SELECT id FROM local_sync_flight LIMIT 1') !=
            null) {
          throw const VaultSyncException(SyncIssue.paused);
        }
        final rows = await _syncRows(
          db,
          'SELECT * FROM local_sync_inbox ORDER BY sequence',
        );
        final latest = <String, SyncRecord>{};
        for (final row in rows) {
          final value = SyncRecord(
            record: EncryptedRecord.decode(row['envelope'] as String),
            revision: row['revision'] as int,
            sequence: row['sequence'] as int,
            deleted: row['deleted'] == 1,
          );
          latest[value.id] = value;
        }
        for (final record in latest.values) {
          await _mergeSyncRecord(
            record,
            state,
            next,
            force: state.fullReconcile,
          );
        }
        if (state.fullReconcile) {
          final locals = await db.select(db.localVaultRecords).get();
          for (final local in locals) {
            if (latest.containsKey(local.id)) continue;
            await db.customStatement(
              'DELETE FROM local_vault_outbox WHERE record_id=?',
              [local.id],
            );
            await _queue(
              local.id,
              local.envelope,
              local.revision,
              local.deleted,
            );
            await db.customStatement(
              'DELETE FROM local_sync_shadow WHERE id=?',
              [local.id],
            );
          }
        }
        await _repairSyncTree(next);
        await db.customStatement('DELETE FROM local_sync_inbox');
        await db.customStatement('DELETE FROM local_sync_downloads');
        await db.customStatement('DELETE FROM local_sync_chunks');
        await db.customStatement(
          'UPDATE local_sync_state SET cursor=pull_cursor,pull_until=NULL,full_reconcile=0,retry_at=0,retry_count=0 WHERE id=1',
        );
      },
      records: true,
      committed: () {
        _cache
          ..clear()
          ..addAll(next);
      },
    );
  }

  Future<void> conflictSyncFlight(String op, SyncRecord? remote) async {
    final next = <String, VaultItem>{};
    await _syncTx(
      () async {
        next.addAll(_cache);
        final db = _owner._database,
            row = await _syncOne(
              db,
              'SELECT * FROM local_sync_flight WHERE operation_id=?',
              [op],
            );
        if (row == null) return;
        final flight = SyncFlight._(row), state = await _bound(flight.binding);
        if (remote != null && remote.id != flight.recordId) {
          throw const VaultSyncException(SyncIssue.protocol);
        }
        if (remote != null) _decodeSync(remote);
        await db.customStatement(
          'DELETE FROM local_sync_flight WHERE operation_id=?',
          [op],
        );
        if (remote == null) {
          await db.customStatement('DELETE FROM local_sync_shadow WHERE id=?', [
            flight.recordId,
          ]);
          await db.customStatement(
            'DELETE FROM local_vault_outbox WHERE operation_id=?',
            [op],
          );
          final local = await (db.select(
            db.localVaultRecords,
          )..where((r) => r.id.equals(flight.recordId))).getSingle();
          await _queue(local.id, local.envelope, local.revision, local.deleted);
        } else {
          await _mergeSyncRecord(remote, state, next, force: true);
        }
        await _repairSyncTree(next);
      },
      records: true,
      committed: () {
        _cache
          ..clear()
          ..addAll(next);
      },
    );
  }

  Future<List<SyncConflict>> syncConflicts() => _syncTx(
    () async => [
      for (final item in _cache.values)
        if (item.review != null) SyncConflict._(item),
    ],
  );
  Future<void> deferSync(DateTime until) => _syncTx(() async {
    await _owner._database.customStatement(
      'UPDATE local_sync_state SET retry_at=?,retry_count=min(retry_count+1,12) WHERE id=1',
      [until.toUtc().millisecondsSinceEpoch],
    );
  });

  Future<void> beginSyncSnapshot(int until, {int? binding}) =>
      _syncTx(() async {
        final state = await _bound(binding);
        if (until < state.pullCursor ||
            (state.pullUntil != null && state.pullUntil != until)) {
          throw const VaultSyncException(SyncIssue.protocol);
        }
        await _owner._database.customStatement(
          'UPDATE local_sync_state SET pull_until=? WHERE id=1',
          [until],
        );
      });
  Future<String?> cachedSyncChunk(
    int sequence,
    int part,
    String reference, {
    int? binding,
  }) => _syncTx(() async {
    await _bound(binding);
    final row = await _syncOne(
      _owner._database,
      'SELECT chunk FROM local_sync_chunks WHERE sequence=? AND part=? AND reference=?',
      [sequence, part, reference],
    );
    return row?['chunk'] as String?;
  });
  Future<void> saveSyncChunk(
    int sequence,
    int part,
    String reference,
    String chunk, {
    int? binding,
  }) => _syncTx(() async {
    await _bound(binding);
    if (sequence < 1 ||
        part < 0 ||
        part >= 86 ||
        reference.length > 2048 ||
        chunk.isEmpty ||
        chunk.length > 16384) {
      throw const VaultSyncException(SyncIssue.protocol);
    }
    final decoded = base64Decode(chunk);
    try {
      if (base64Encode(decoded) != chunk) {
        throw const VaultSyncException(SyncIssue.protocol);
      }
    } finally {
      decoded.fillRange(0, decoded.length, 0);
    }
    await _owner._database.customStatement(
      'DELETE FROM local_sync_chunks WHERE sequence<>?',
      [sequence],
    );
    await _owner._database.customStatement(
      'INSERT OR REPLACE INTO local_sync_chunks(sequence,part,reference,chunk) VALUES(?,?,?,?)',
      [sequence, part, reference, chunk],
    );
  });
  Future<SyncRecord?> cachedSyncDownload(
    int sequence,
    String reference, {
    int? binding,
  }) => _syncTx(() async {
    await _bound(binding);
    final row = await _syncOne(
      _owner._database,
      'SELECT * FROM local_sync_downloads WHERE sequence=? AND reference=?',
      [sequence, reference],
    );
    return row == null
        ? null
        : SyncRecord(
            record: EncryptedRecord.decode(row['envelope'] as String),
            revision: row['revision'] as int,
            sequence: sequence,
            deleted: row['deleted'] == 1,
          );
  });
  Future<void> saveSyncDownload(
    SyncRecord value,
    String reference, {
    int? binding,
  }) => _syncTx(() async {
    await _bound(binding);
    _decodeSync(value);
    await _owner._database.customStatement(
      'INSERT OR REPLACE INTO local_sync_downloads(sequence,id,revision,envelope,deleted,reference) VALUES(?,?,?,?,?,?)',
      [
        value.sequence,
        value.id,
        value.revision,
        value.record.encode(),
        value.deleted ? 1 : 0,
        reference,
      ],
    );
    await _owner._database.customStatement(
      'DELETE FROM local_sync_chunks WHERE sequence=?',
      [value.sequence],
    );
  });
  Future<void> dropSyncDownload(int sequence) => _syncTx(() async {
    await _owner._database.customStatement(
      'DELETE FROM local_sync_chunks WHERE sequence=?',
      [sequence],
    );
    await _owner._database.customStatement(
      'DELETE FROM local_sync_downloads WHERE sequence=?',
      [sequence],
    );
  });
  Future<void> requireSyncReconciliation() => _syncTx(() async {
    final db = _owner._database;
    await db.customStatement(
      'UPDATE local_sync_state SET binding=binding+1,cursor=0,pull_cursor=0,pull_until=NULL,full_reconcile=1,retry_at=0,retry_count=0 WHERE id=1',
    );
    for (final table in [
      'local_sync_flight',
      'local_sync_inbox',
      'local_sync_chunks',
      'local_sync_downloads',
    ]) {
      await db.customStatement('DELETE FROM $table');
    }
  });

  Future<void> resolveSyncConflict(String id, SyncResolution choice) async {
    final next = <String, VaultItem>{};
    await _syncTx(
      () async {
        next.addAll(_cache);
        final copy = next[id];
        if (copy?.review == null) return;
        if (await _syncOne(
              _owner._database,
              'SELECT id FROM local_sync_flight LIMIT 1',
            ) !=
            null) {
          throw const VaultSyncException(SyncIssue.paused);
        }
        final review = copy!.review!;
        Future<void> remove(String target) async {
          final old = next[target];
          if (old == null) return;
          if (old.type == 'folder')
            for (final child
                in next.values.where((v) => v.folderId == target).toList()) {
              final moved = child.copyWith(folderId: null);
              next[moved.id] = moved;
              await _saveSyncLocal(
                moved.id,
                _sealSync(moved),
                false,
                queue: true,
              );
            }
          final row = await (_owner._database.select(
            _owner._database.localVaultRecords,
          )..where((r) => r.id.equals(target))).getSingle();
          await _saveSyncLocal(target, row.envelope, true, queue: true);
          next.remove(target);
        }

        if (review.kind == 'folderRepair' ||
            choice == SyncResolution.keepBoth) {
          final value = copy.copyWith(review: null);
          next[id] = value;
          await _saveSyncLocal(id, _sealSync(value), false, queue: true);
        } else if (choice == SyncResolution.keepCloud) {
          await remove(id);
        } else {
          await remove(review.originalId);
          if (review.localDeleted) {
            await remove(id);
          } else {
            final value = copy.copyWith(review: null);
            next[id] = value;
            await _saveSyncLocal(id, _sealSync(value), false, queue: true);
          }
        }
        LocalVault._validateTree(next);
      },
      records: true,
      committed: () {
        _cache
          ..clear()
          ..addAll(next);
      },
    );
  }

  Future<Map<String, dynamic>?> syncCredentialIntent() => _syncTx(() async {
    final row = await _syncOne(
      _owner._database,
      'SELECT * FROM local_sync_intent WHERE id=1',
    );
    if (row == null) return null;
    final record = EncryptedRecord.decode(row['envelope'] as String);
    final plain = _key!.openRecord(
      record,
      row['operation_id'] as String,
      'apiKey',
    );
    try {
      final item = VaultItem.decodePayload(record.recordId, 'apiKey', plain);
      final value = jsonDecode(item.fields['apiKey']!);
      if (value is! Map<String, dynamic>) throw const VaultDataException();
      return value;
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
  });
  Future<void> saveSyncCredentialIntent(
    String operationId,
    Map<String, Object?> value,
  ) => _syncTx(() async {
    if (await _syncOne(
          _owner._database,
          'SELECT id FROM local_sync_intent WHERE id=1',
        ) !=
        null) {
      throw const VaultSyncException(SyncIssue.paused);
    }
    final item = VaultItem(
      id: operationId,
      type: 'apiKey',
      title: 'Pending credential update',
      fields: {'apiKey': jsonEncode(value)},
    );
    await _owner._database.customStatement(
      'INSERT INTO local_sync_intent(id,operation_id,envelope) VALUES(1,?,?)',
      [operationId, _sealSync(item)],
    );
  });
  Future<void> clearSyncCredentialIntent(String operationId) =>
      _syncTx(() async {
        await _owner._database.customStatement(
          'DELETE FROM local_sync_intent WHERE operation_id=?',
          [operationId],
        );
      });
  Future<void> completeSyncCredentials(
    UnlockedVault candidate,
    String operationId,
    int credentials,
    int revision,
  ) => adoptSyncHeader(
    candidate,
    operationId: operationId,
    credentials: credentials,
    revision: revision,
  );
  Future<void> adoptSyncHeader(
    UnlockedVault candidate, {
    String? operationId,
    int? credentials,
    int? revision,
  }) async {
    var taken = false;
    if (identical(_key, candidate)) {
      _active();
      return;
    }
    try {
      await _syncTx(
        () async {
          if (!_key!.hasSameVaultKey(candidate)) {
            throw const VaultCryptoException();
          }
          if (operationId != null) {
            final intent = await _syncOne(
              _owner._database,
              'SELECT operation_id FROM local_sync_intent WHERE id=1',
            );
            if (intent?['operation_id'] != operationId ||
                credentials == null ||
                revision == null) {
              throw const VaultSyncException(SyncIssue.changed);
            }
            await _owner._database.customStatement(
              'UPDATE local_sync_state SET credential_generation=?,header_revision=? WHERE id=1',
              [credentials, revision],
            );
            await _owner._database.customStatement(
              'DELETE FROM local_sync_intent WHERE operation_id=?',
              [operationId],
            );
          }
          await (_owner._database.update(
            _owner._database.localVaultHeaders,
          )..where((r) => r.id.equals(1))).write(
            LocalVaultHeadersCompanion(
              header: Value(candidate.header.encode()),
            ),
          );
        },
        records: true,
        committed: () {
          final old = _key;
          _key = candidate;
          taken = true;
          old?.dispose();
        },
      );
    } finally {
      if (!taken) candidate.dispose();
    }
  }
}
