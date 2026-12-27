import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:null_core/null_core.dart';
import 'package:null_vault/main.dart';
import 'package:null_vault/src/vault_controller.dart';

import 'vault_controller_test.dart' show ManualTimer;

void main() {
  late Directory dir;
  late VaultController controller;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('null-sync-ui-');
    controller = VaultController(
      openVault: () => LocalVault.open(File('${dir.path}/vault.sqlite')),
      timerFactory: (_, callback) => ManualTimer(callback),
    );
    await controller.start();
  });
  tearDown(() async {
    await controller.shutdown();
    await dir.delete(recursive: true);
  });
  Future<void> pump(WidgetTester tester, Size size, ThemeMode mode) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [vaultControllerProvider.overrideWithValue(controller)],
        child: NullApp(initialTheme: mode),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'join fits phone and desktop themes; credentials are masked and invalid origins cannot connect',
    (tester) async {
      for (final size in [const Size(320, 800), const Size(1200, 900)]) {
        for (final theme in ThemeMode.values.where(
          (v) => v != ThemeMode.system,
        )) {
          await tester.pumpWidget(const SizedBox.shrink());
          await pump(tester, size, theme);
          final join = find.text('Connect an existing cloud vault');
          await tester.ensureVisible(join);
          await tester.tap(join);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final scroll = find
              .descendant(
                of: find.byKey(const ValueKey('sync-scroll')),
                matching: find.byType(Scrollable),
              )
              .first;
          final password = find.byKey(const ValueKey('sync-Master password'));
          await tester.scrollUntilVisible(password, 200, scrollable: scroll);
          final input = tester.widget<EditableText>(
            find.descendant(of: password, matching: find.byType(EditableText)),
          );
          expect(input.obscureText, isTrue);
          expect(input.enableIMEPersonalizedLearning, isFalse);
          await tester.enterText(
            find.byKey(const ValueKey('sync-Server origin')),
            'http://untrusted.null.example',
          );
          final button = find.widgetWithText(FilledButton, 'Sign in');
          await tester.scrollUntilVisible(button, 200, scrollable: scroll);
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(
            find.text('Use an HTTPS origin without a path.'),
            findsOneWidget,
          );
          expect(controller.syncBusy, isFalse);
          expect(tester.takeException(), isNull);
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'sync settings explain memory-only sessions and lock removes secret fields',
    (tester) async {
      await tester.runAsync(() async {
        await controller.prepareVault(
          Uint8List.fromList(utf8.encode('NULL synthetic UI master')),
        );
        await controller.confirmRecovery();
        await controller.unlock(
          Uint8List.fromList(utf8.encode('NULL synthetic UI master')),
        );
        await pump(tester, const Size(390, 844), ThemeMode.dark);
        // Navigate through the actual approved widget home's settings control.
        final settings = find.text('Settings');
        await tester.tap(settings.first);
        await tester.pumpAndSettle();
        final cloud = find.text('Cloud sync and devices');
        await tester.ensureVisible(cloud);
        await tester.tap(cloud);
        await tester.pumpAndSettle();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(
          find.text(
            'Sign-in lasts until the vault locks. No session token is saved to disk.',
          ),
          findsOneWidget,
        );
        final secret = find.byKey(const ValueKey('sync-Master password'));
        await tester.scrollUntilVisible(
          secret,
          200,
          scrollable: find
              .descendant(
                of: find.byKey(const ValueKey('sync-scroll')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.enterText(secret, 'SYNTHETIC_FORM_CANARY');
        controller.lock();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('sync-Master password')),
          findsNothing,
        );
        expect(find.text('SYNTHETIC_FORM_CANARY'), findsNothing);
        expect(controller.syncConnected, isFalse);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    },
  );
}
