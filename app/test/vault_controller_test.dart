import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:null_core/null_core.dart';
import 'package:null_vault/src/vault_controller.dart';

final class ManualTimer implements Timer {
  ManualTimer(this.callback);
  final void Function() callback;
  @override
  bool isActive = true;
  @override
  int get tick => 0;
  @override
  void cancel() => isActive = false;
  void fire() {
    if (isActive) {
      isActive = false;
      callback();
    }
  }
}

Uint8List bytes(String value) => Uint8List.fromList(utf8.encode(value));

void main() {
  late Directory directory;
  late VaultController controller;
  late ManualTimer timer;
  late Duration scheduled;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('null-controller-');
    controller = VaultController(
      openVault: () => LocalVault.open(File('${directory.path}/vault.sqlite')),
      timerFactory: (duration, callback) {
        scheduled = duration;
        return timer = ManualTimer(callback);
      },
    );
    await controller.start();
  });
  tearDown(() async {
    await controller.shutdown();
    await directory.delete(recursive: true);
  });

  Future<void> create() async {
    final password = bytes('synthetic-master');
    expect(await controller.prepareVault(password), isTrue);
    expect(password.every((value) => value == 0), isTrue);
    expect(controller.stage, VaultStage.recovery);
    expect(controller.recoveryKey!.length, greaterThan(40));
    expect(await controller.confirmRecovery(), isTrue);
    expect(controller.stage, VaultStage.locked);
    expect(controller.recoveryKey, isNull);
  }

  test('setup confirmation, unlock and CRUD use encrypted storage', () async {
    expect(controller.stage, VaultStage.setup);
    await create();
    expect(await controller.unlock(bytes('synthetic-wrong')), isFalse);
    expect(controller.stage, VaultStage.locked);
    expect(await controller.unlock(bytes('synthetic-master')), isTrue);
    expect(
      await controller.save(
        VaultItem(
          id: 'one',
          type: 'note',
          title: 'Synthetic note',
          fields: {'note': 'Synthetic body'},
        ),
      ),
      isTrue,
    );
    expect(controller.items.single.title, 'Synthetic note');
    expect(scheduled, const Duration(minutes: 5));
    timer.fire();
    expect(controller.stage, VaultStage.locked);
    expect(controller.items, isEmpty);
    expect(await controller.unlock(bytes('synthetic-master')), isTrue);
    expect(controller.search('body').single.id, 'one');
  });
  test('background lock invalidates pending creation and unlock', () async {
    final pendingCreation = controller.prepareVault(bytes('synthetic-master'));
    controller.lock();
    expect(await pendingCreation, isFalse);
    expect(controller.stage, VaultStage.setup);
    expect(controller.recoveryKey, isNull);
    await create();
    final pendingUnlock = controller.unlock(bytes('synthetic-master'));
    controller.lock();
    expect(await pendingUnlock, isFalse);
    expect(controller.stage, VaultStage.locked);
    expect(controller.items, isEmpty);
  });
  test(
    'startup and item failures never expose exception or field content',
    () async {
      await create();
      await controller.unlock(bytes('synthetic-master'));
      expect(
        await controller.save(
          VaultItem(
            id: 'bad',
            type: 'note',
            title: 'synthetic-private-canary',
            folderId: 'missing',
          ),
        ),
        isFalse,
      );
      expect(controller.error, isNot(contains('synthetic-private-canary')));
      final broken = VaultController(
        openVault: () async => throw StateError('synthetic-native-internal'),
      );
      await broken.start();
      expect(broken.stage, VaultStage.failure);
      expect(broken.error, isNot(contains('synthetic-native-internal')));
      await broken.shutdown();
    },
  );
}
