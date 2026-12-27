import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:null_core/null_core.dart';
import 'package:null_vault/src/device_unlock.dart';
import 'package:null_vault/src/vault_controller.dart';

import 'vault_controller_test.dart' show ManualTimer;

class FakeDevice extends DeviceUnlockBridge {
  bool enrolled = false;
  Uint8List? stored;
  Completer<Uint8List>? delayed;
  @override
  bool get supported => true;
  @override
  Future<Map<String, bool>> status(VaultHeader header) async => {
    'available': true,
    'enrolled': enrolled,
  };
  @override
  Future<void> enroll(VaultHeader header, Uint8List capsule) async {
    stored = Uint8List.fromList(capsule);
    enrolled = true;
    capsule.fillRange(0, capsule.length, 0);
  }

  @override
  Future<Uint8List> unlock(VaultHeader header) async =>
      delayed == null ? Uint8List.fromList(stored!) : await delayed!.future;
  @override
  Future<void> cancel() async {}
  @override
  Future<void> disable(VaultHeader header) async {
    stored?.fillRange(0, stored!.length, 0);
    stored = null;
    enrolled = false;
  }
}

void main() {
  late Directory dir;
  late VaultController controller;
  late FakeDevice device;
  Uint8List password() =>
      Uint8List.fromList(utf8.encode('NULL synthetic biometric master'));
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('null-biometric-controller-');
    device = FakeDevice();
    controller = VaultController(
      openVault: () => LocalVault.open(File('${dir.path}/vault.sqlite')),
      deviceUnlock: device,
      timerFactory: (_, callback) => ManualTimer(callback),
    );
    await controller.start();
    await controller.prepareVault(password());
    await controller.confirmRecovery();
    await controller.unlock(password());
  });
  tearDown(() async {
    device.stored?.fillRange(0, device.stored!.length, 0);
    await controller.shutdown();
    await dir.delete(recursive: true);
  });
  test(
    'biometric unlock restores records but cannot authorize fresh enrollment',
    () async {
      await controller.save(
        VaultItem(
          id: controller.newItemId(),
          type: 'note',
          title: 'Synthetic biometric item',
        ),
      );
      expect(await controller.enableBiometrics(), isTrue);
      controller.lock();
      expect(await controller.unlockBiometrics(), isTrue);
      expect(controller.items.single.title, 'Synthetic biometric item');
      expect(await controller.enableBiometrics(), isFalse);
      controller.lock();
      expect(await controller.unlock(password()), isTrue);
    },
  );
  test(
    'late OS result after background lock is wiped and cannot reopen the vault',
    () async {
      await controller.enableBiometrics();
      controller.lock();
      device.delayed = Completer();
      final pending = controller.unlockBiometrics();
      await Future<void>.delayed(Duration.zero);
      controller.lock();
      final late = Uint8List.fromList(device.stored!);
      device.delayed!.complete(late);
      expect(await pending, isFalse);
      expect(controller.stage, VaultStage.locked);
      expect(late.every((v) => v == 0), isTrue);
    },
  );
}
