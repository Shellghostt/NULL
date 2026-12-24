import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:null_core/null_core.dart';
import 'package:null_vault/src/vault_controller.dart';

import 'vault_controller_test.dart' show ManualTimer;

Uint8List _bytes(String value) => Uint8List.fromList(utf8.encode(value));
void main() {
  test(
    'restore requires new recovery acknowledgement and survives restart',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'null-restore-ui-',
      );
      final file = File('${directory.path}/vault.sqlite');
      final controller = VaultController(
        openVault: () => LocalVault.open(file),
        timerFactory: (_, callback) => ManualTimer(callback),
      );
      await controller.start();
      final backup = await VaultBackup.encode([
        VaultItem(
          id: 'one',
          type: 'login',
          title: 'Synthetic restored item',
          fields: {'password': 'synthetic-restored-password'},
        ),
      ], _bytes('synthetic-backup-password'));
      try {
        expect(
          await controller.prepareRestore(
            backup,
            _bytes('synthetic-wrong'),
            _bytes('synthetic-new-master'),
          ),
          isFalse,
        );
        expect(controller.stage, VaultStage.setup);
        expect(
          await controller.prepareRestore(
            backup,
            _bytes('synthetic-backup-password'),
            _bytes('synthetic-new-master'),
          ),
          isTrue,
        );
        expect(controller.stage, VaultStage.recovery);
        expect(controller.restoring, isTrue);
        expect(controller.restoreCount, 1);
        expect(await controller.confirmRecovery(), isTrue);
        expect(controller.stage, VaultStage.locked);
        expect(await controller.unlock(_bytes('synthetic-new-master')), isTrue);
        expect(controller.items.single.title, 'Synthetic restored item');
        final exported = await controller.exportBackup(
          _bytes('synthetic-independent-backup'),
        );
        expect(exported, isNotNull);
        controller.lock();
        final snapshot = await VaultBackup.decode(
          exported!,
          _bytes('synthetic-independent-backup'),
        );
        expect(
          snapshot.items.single.fields['password'],
          'synthetic-restored-password',
        );
        snapshot.dispose();
        exported.fillRange(0, exported.length, 0);
      } finally {
        await controller.shutdown();
        await directory.delete(recursive: true);
      }
    },
  );
  test(
    'lock cancels pending backup/restore and clears prepared contents',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'null-tools-lock-',
      );
      final controller = VaultController(
        openVault: () =>
            LocalVault.open(File('${directory.path}/vault.sqlite')),
        timerFactory: (_, callback) => ManualTimer(callback),
      );
      await controller.start();
      final backup = await VaultBackup.encode([
        VaultItem(id: 'one', type: 'note', title: 'Synthetic note'),
      ], _bytes('synthetic-backup'));
      try {
        final pending = controller.prepareRestore(
          backup,
          _bytes('synthetic-backup'),
          _bytes('synthetic-new-master'),
        );
        controller.lock();
        expect(await pending, isFalse);
        expect(controller.restoring, isFalse);
        expect(controller.recoveryKey, isNull);
        await controller.prepareVault(_bytes('synthetic-master'));
        await controller.confirmRecovery();
        await controller.unlock(_bytes('synthetic-master'));
        final export = controller.exportBackup(_bytes('synthetic-backup'));
        controller.lock();
        expect(await export, isNull);
        expect(controller.items, isEmpty);
      } finally {
        await controller.shutdown();
        await directory.delete(recursive: true);
      }
    },
  );
}
