import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

part 'local_vault_database.g.dart';

class LocalVaultHeaders extends Table {
  IntColumn get id => integer()();
  TextColumn get header => text()();
  IntColumn get generation => integer().withDefault(const Constant(0))();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class LocalVaultRecords extends Table {
  TextColumn get id => text()();
  TextColumn get envelope => text()();
  IntColumn get revision => integer()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class LocalVaultOutbox extends Table {
  TextColumn get operationId => text()();
  TextColumn get recordId => text()();
  TextColumn get envelope => text()();
  IntColumn get revision => integer()();
  BoolColumn get deleted => boolean()();
  @override
  Set<Column<Object>> get primaryKey => {operationId};
}

/// Contains encrypted envelopes only. Never enable SQL statement logging.
@DriftDatabase(tables: [LocalVaultHeaders, LocalVaultRecords, LocalVaultOutbox])
class LocalVaultDatabase extends _$LocalVaultDatabase {
  LocalVaultDatabase(super.executor);

  factory LocalVaultDatabase.forFile(File file) => LocalVaultDatabase(
    NativeDatabase(
      file,
      logStatements: false,
      setup: (database) {
        database.execute('PRAGMA journal_mode=WAL');
        database.execute('PRAGMA synchronous=FULL');
        database.execute('PRAGMA foreign_keys=ON');
      },
    ),
  );

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => transaction(() async {
      await m.createAll();
      await _createSync();
      await customStatement('PRAGMA user_version=2');
    }),
    onUpgrade: (m, from, to) async {
      if (from != 1 || to != 2) {
        throw StateError('Unsupported vault schema version.');
      }
      await transaction(() async {
        await _createSync();
        await customStatement('PRAGMA user_version=2');
      });
    },
  );

  Future<void> _createSync() async {
    for (final sql in [
      'CREATE TABLE local_sync_device(id INTEGER PRIMARY KEY CHECK(id=1), device_id TEXT NOT NULL)',
      'CREATE TABLE local_sync_state(id INTEGER PRIMARY KEY CHECK(id=1),origin TEXT NOT NULL,device_id TEXT NOT NULL,generation TEXT NOT NULL DEFAULT \'\',binding INTEGER NOT NULL DEFAULT 0,cursor INTEGER NOT NULL DEFAULT 0,pull_cursor INTEGER NOT NULL DEFAULT 0,pull_until INTEGER,credential_generation INTEGER NOT NULL DEFAULT 0,header_revision INTEGER NOT NULL DEFAULT 0,full_reconcile INTEGER NOT NULL DEFAULT 1,retry_at INTEGER NOT NULL DEFAULT 0,retry_count INTEGER NOT NULL DEFAULT 0)',
      'CREATE TABLE local_sync_shadow(id TEXT PRIMARY KEY,generation TEXT NOT NULL,revision INTEGER NOT NULL,sequence INTEGER NOT NULL,envelope TEXT NOT NULL,deleted INTEGER NOT NULL)',
      'CREATE TABLE local_sync_flight(id INTEGER PRIMARY KEY CHECK(id=1),operation_id TEXT NOT NULL,record_id TEXT NOT NULL,envelope TEXT NOT NULL,local_revision INTEGER NOT NULL,deleted INTEGER NOT NULL,base_revision INTEGER NOT NULL,generation TEXT NOT NULL,binding INTEGER NOT NULL,next_chunk INTEGER NOT NULL DEFAULT 0)',
      'CREATE TABLE local_sync_inbox(sequence INTEGER PRIMARY KEY,id TEXT NOT NULL,revision INTEGER NOT NULL,envelope TEXT NOT NULL,deleted INTEGER NOT NULL)',
      'CREATE TABLE local_sync_downloads(sequence INTEGER PRIMARY KEY,id TEXT NOT NULL,revision INTEGER NOT NULL,envelope TEXT NOT NULL,deleted INTEGER NOT NULL,reference TEXT NOT NULL)',
      'CREATE TABLE local_sync_chunks(sequence INTEGER NOT NULL,part INTEGER NOT NULL,reference TEXT NOT NULL,chunk TEXT NOT NULL,PRIMARY KEY(sequence,part))',
      'CREATE TABLE local_sync_intent(id INTEGER PRIMARY KEY CHECK(id=1),operation_id TEXT NOT NULL,envelope TEXT NOT NULL)',
    ]) {
      await customStatement(sql);
    }
  }
}
