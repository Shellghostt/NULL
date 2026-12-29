import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:null_core/null_core.dart';

Future<void> main(List<String> args) async {
  if (args.length != 2 || !['create', 'verify'].contains(args[0])) {
    throw StateError('Expected fixture action and owned path.');
  }
  final file = File(args[1]).absolute;
  final root = Directory.current.parent.parent.absolute.path;
  final prefix =
      '$root${Platform.pathSeparator}.local'
      '${Platform.pathSeparator}installer-acceptance-';
  if (!file.path.startsWith(prefix) ||
      await FileSystemEntity.isLink(file.parent.path)) {
    throw StateError(
      'Refusing fixture outside the owned acceptance directory.',
    );
  }
  if (args[0] == 'create' && await file.exists()) {
    throw StateError('Refusing to replace an existing fixture vault.');
  }
  Uint8List password() =>
      Uint8List.fromList(utf8.encode('NULL synthetic installer master'));
  final store = await LocalVault.open(file);
  try {
    if (args[0] == 'create') {
      final prepared = await (await VaultCrypto.initialize()).createVault(
        'synthetic-installer-vault',
        password(),
      );
      try {
        await store.initialize(prepared.header);
      } finally {
        prepared.unlocked.dispose();
        prepared.recoveryKey.dispose();
      }
      final session = await store.unlock(password());
      await session.put(
        VaultItem(
          id: 'synthetic-installer-note',
          type: 'note',
          title: 'Installer preservation fixture',
          fields: {'note': 'NULL synthetic retained encrypted value'},
        ),
      );
    } else {
      final session = await store.unlock(password());
      if (session.items.length != 1 ||
          session.items.single.fields['note'] !=
              'NULL synthetic retained encrypted value') {
        throw StateError('Encrypted installer fixture was not preserved.');
      }
    }
  } finally {
    await store.close();
  }
  stdout.writeln('Synthetic encrypted installer vault ${args[0]} passed.');
}
