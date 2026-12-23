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
  int get schemaVersion => 1;
}
