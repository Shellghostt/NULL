import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:null_core/null_core.dart';
import 'package:null_core/src/local_vault_database.dart';
import 'package:test/test.dart';

// Inspect an already-existing version without running the production migration.
class InspectionDatabase extends LocalVaultDatabase {
  InspectionDatabase(File file, this.version) : super(NativeDatabase(file));
  final int version;
  @override
  int get schemaVersion => version;
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (_, _, _) async =>
        throw StateError('Unexpected inspection upgrade'),
  );
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Directory directory;
  late File file;
  late LocalVaultDatabase database;
  late LocalVault store;
  late CreatedVault created;
  late String envelope;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('null-migration-safety-');
    file = File('${directory.path}/vault.sqlite');
    database = LocalVaultDatabase.forFile(file);
    store = await LocalVault.openDatabase(database);
    created = await (await VaultCrypto.initialize()).createVault(
      'MMMMMMMMMMMMMMMMMMMMMM',
      Uint8List.fromList(utf8.encode('NULL synthetic migration master')),
    );
    await store.initialize(created.header);
    final session = await store.unlock(
      Uint8List.fromList(utf8.encode('NULL synthetic migration master')),
    );
    await session.put(
      VaultItem(id: 'synthetic', type: 'note', title: 'Synthetic migration'),
    );
    envelope = (await store.pendingChanges()).single.envelope;
  });
  tearDown(() async {
    await store.close();
    created.unlocked.dispose();
    created.recoveryKey.dispose();
    await directory.delete(recursive: true);
  });

  test(
    'future schema is refused without changing its version or ciphertext',
    () async {
      await database.customStatement('CREATE TABLE future_marker(value TEXT)');
      await database.customStatement('PRAGMA user_version=99');
      await store.close();
      store = await LocalVault.open(file);
      await expectLater(store.exists, throwsA(isA<VaultStorageException>()));
      await store.close();
      final inspect = InspectionDatabase(file, 99);
      try {
        expect(
          (await inspect.customSelect('PRAGMA user_version').getSingle())
              .read<int>('user_version'),
          99,
        );
        expect(
          (await inspect
                  .customSelect(
                    "SELECT name FROM sqlite_master WHERE name='future_marker'",
                  )
                  .get())
              .length,
          1,
        );
        expect(
          (await inspect.select(inspect.localVaultOutbox).getSingle()).envelope,
          envelope,
        );
      } finally {
        await inspect.close();
      }
    },
  );

  test('interrupted schema-one upgrade rolls back added tables and preserves pending edits', () async {
    final names = await database
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' AND name LIKE 'local_sync_%'",
        )
        .get();
    for (final row in names) {
      final name = row.read<String>('name');
      if (!RegExp(r'^local_sync_[a-z_]+$').hasMatch(name))
        throw StateError('Unexpected synthetic schema');
      await database.customStatement('DROP TABLE $name');
    }
    // A deliberate legacy collision interrupts the third CREATE TABLE.
    await database.customStatement(
      'CREATE TABLE local_sync_shadow(synthetic INTEGER)',
    );
    await database.customStatement('PRAGMA user_version=1');
    await store.close();
    store = await LocalVault.open(file);
    await expectLater(store.exists, throwsA(isA<VaultStorageException>()));
    await store.close();
    final inspect = InspectionDatabase(file, 1);
    try {
      expect(
        (await inspect.customSelect('PRAGMA user_version').getSingle())
            .read<int>('user_version'),
        1,
      );
      expect(
        await inspect
            .customSelect(
              "SELECT name FROM sqlite_master WHERE name IN ('local_sync_device','local_sync_state')",
            )
            .get(),
        isEmpty,
      );
      expect(
        (await inspect.select(inspect.localVaultOutbox).getSingle()).envelope,
        envelope,
      );
      await inspect.customStatement('DROP TABLE local_sync_shadow');
    } finally {
      await inspect.close();
    }
    store = await LocalVault.open(file);
    final session = await store.unlock(
      Uint8List.fromList(utf8.encode('NULL synthetic migration master')),
    );
    expect(session.items.single.title, 'Synthetic migration');
    expect((await store.pendingChanges()).single.envelope, envelope);
  });
}
