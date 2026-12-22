import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:sodium/sodium.dart';

part 'foundation.g.dart';

/// This table contains a public build probe, never vault data.
class FoundationMarkers extends Table {
  IntColumn get id => integer()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [FoundationMarkers])
class FoundationDatabase extends _$FoundationDatabase {
  FoundationDatabase(File file) : super(NativeDatabase(file));

  @override
  int get schemaVersion => 1;
}

final class FoundationReport {
  const FoundationReport(this.sodiumVersion, this.storageReady);

  final String sodiumVersion;
  final bool storageReady;
}

/// Loads the actual native libraries and verifies a close/reopen storage cycle.
/// No keys, passwords, authentication, or vault format are implemented here.
Future<FoundationReport> checkFoundation(File file) async {
  final sodium = await SodiumInit.init();
  const marker = 'NULL public foundation probe';
  await file.parent.create(recursive: true);

  final writer = FoundationDatabase(file);
  try {
    await writer
        .into(writer.foundationMarkers)
        .insertOnConflictUpdate(
          FoundationMarkersCompanion.insert(id: const Value(1), value: marker),
        );
  } finally {
    await writer.close();
  }

  final reader = FoundationDatabase(file);
  try {
    final row = await (reader.select(
      reader.foundationMarkers,
    )..where((table) => table.id.equals(1))).getSingle();
    if (row.value != marker) {
      throw StateError('Foundation persistence check failed');
    }
    return FoundationReport(sodium.version.toString(), true);
  } finally {
    await reader.close();
  }
}
