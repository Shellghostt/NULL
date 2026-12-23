import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:null_core/null_core.dart';
import 'package:null_vault/main.dart';
import 'package:null_vault/src/secure_clipboard.dart';
import 'package:null_vault/src/vault_controller.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native setup, recovery confirmation, CRUD and lock', (
    tester,
  ) async {
    late Directory directory;
    late VaultController controller;
    await tester.runAsync(() async {
      directory = await Directory.systemTemp.createTemp('null-synthetic-ui-');
      controller = VaultController(
        openVault: () =>
            LocalVault.open(File('${directory.path}/vault.sqlite')),
      );
      await controller.start();
    });
    try {
      final status = await SecureClipboard.channel
          .invokeMapMethod<String, dynamic>('getPrivacyStatus');
      if (Platform.isAndroid) {
        expect(status?['screenshotsBlocked'], isTrue);
      } else {
        expect(status?['sessionLockNotifications'], isA<bool>());
      }
      await tester.pumpWidget(
        ProviderScope(
          overrides: [vaultControllerProvider.overrideWithValue(controller)],
          child: const NullApp(),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> clickAndWait(String key) async {
        final target = find.byKey(ValueKey(key));
        await tester.ensureVisible(target);
        await tester.runAsync(() async {
          await tester.tap(target);
          final deadline = DateTime.now().add(const Duration(seconds: 30));
          while (controller.busy) {
            if (DateTime.now().isAfter(deadline)) {
              fail('Vault operation timed out');
            }
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
        });
        await tester.pumpAndSettle();
      }

      await tester.enterText(
        find.byKey(const ValueKey('master-password')),
        'synthetic-master-password',
      );
      await tester.enterText(
        find.byKey(const ValueKey('confirm-password')),
        'synthetic-master-password',
      );
      await clickAndWait('open-vault');
      expect(find.byKey(const ValueKey('recovery-key')), findsOneWidget);
      final checkbox = find.byType(CheckboxListTile);
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      await clickAndWait('confirm-recovery');
      expect(controller.stage, VaultStage.locked);
      await tester.enterText(
        find.byKey(const ValueKey('master-password')),
        'synthetic-master-password',
      );
      await clickAndWait('open-vault');
      expect(controller.isUnlocked, isTrue);
      await tester.tap(find.byKey(const ValueKey('new-item')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('item-title')),
        'Synthetic phone item',
      );
      await tester.enterText(
        find.byKey(const ValueKey('field-password')),
        'synthetic-phone-password',
      );
      await clickAndWait('save-item');
      expect(controller.items.single.title, 'Synthetic phone item');
      expect(find.text('synthetic-phone-password'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('lock-vault')));
      await tester.pumpAndSettle();
      expect(controller.stage, VaultStage.locked);
      expect(find.text('Synthetic phone item'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        await controller.shutdown();
        await directory.delete(recursive: true);
      });
      binding.reportData = {'vaultUiCheckCompleted': true};
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        await controller.shutdown();
        if (await directory.exists()) await directory.delete(recursive: true);
      });
    }
  });
}
