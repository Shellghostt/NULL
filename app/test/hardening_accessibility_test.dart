import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:null_core/null_core.dart';
import 'package:null_vault/main.dart';
import 'package:null_vault/src/vault_controller.dart';

import 'vault_controller_test.dart' show ManualTimer;

void main() {
  late Directory directory;
  late VaultController controller;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('null-accessibility-');
    controller = VaultController(
      openVault: () => LocalVault.open(File('${directory.path}/vault.sqlite')),
      timerFactory: (_, callback) => ManualTimer(callback),
    );
    await controller.start();
    await controller.prepareVault(
      Uint8List.fromList(utf8.encode('NULL synthetic accessible master')),
    );
    await controller.confirmRecovery();
    await controller.unlock(
      Uint8List.fromList(utf8.encode('NULL synthetic accessible master')),
    );
    await controller.save(
      VaultItem(
        id: 'accessible',
        type: 'login',
        title: 'Synthetic accessible login',
        fields: {
          'username': 'demo@null.example',
          'password': 'NULL-synthetic-accessible-secret',
        },
        favourite: true,
      ),
    );
  });
  tearDown(() async {
    await controller.shutdown();
    await directory.delete(recursive: true);
  });
  Future<void> pump(
    WidgetTester tester,
    ThemeMode mode, {
    double scale = 1,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [vaultControllerProvider.overrideWithValue(controller)],
        child: NullApp(key: UniqueKey(), initialTheme: mode),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'phone actions have labels, contrast and 48dp targets in both themes',
    (tester) async {
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      for (final mode in [ThemeMode.dark, ThemeMode.light]) {
        await pump(tester, mode);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await tester.tap(find.text('Vault').first);
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'large text fits phone list/detail and lock removes secret semantics',
    (tester) async {
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      for (final mode in [ThemeMode.dark, ThemeMode.light]) {
        await pump(tester, mode, scale: 2, size: const Size(320, 740));
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Vault').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Vault').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('item-accessible')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tester.scrollUntilVisible(
        find.byTooltip('Reveal Password'),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('item-detail-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.byTooltip('Reveal Password'));
      await tester.pumpAndSettle();
      expect(find.text('NULL-synthetic-accessible-secret'), findsOneWidget);
      controller.lock();
      await tester.pumpAndSettle();
      expect(find.text('NULL-synthetic-accessible-secret'), findsNothing);
      expect(
        find.bySemanticsLabel(
          RegExp('NULL-synthetic-accessible-secret|demo@null.example'),
        ),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('lock dismisses a pending delete confirmation', (tester) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await pump(tester, ThemeMode.dark);
    await tester.tap(find.text('All your saved items'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('item-accessible')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Delete item'),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('item-detail-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Delete item'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    controller.lock();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byKey(const ValueKey('master-password')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'search after scrolling brings the single matching item into view',
    (tester) async {
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.runAsync(() async {
        for (var index = 0; index < 80; index++) {
          await controller.save(
            VaultItem(
              id: 'scroll_$index',
              type: 'note',
              title: 'Synthetic scroll ${index.toString().padLeft(3, '0')}',
            ),
          );
        }
      });
      await pump(tester, ThemeMode.dark);
      await tester.tap(find.text('All your saved items'));
      await tester.pumpAndSettle();
      await tester.fling(
        find.byKey(const ValueKey('vault-item-list')),
        const Offset(0, -1600),
        2000,
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('vault-search')),
        'Synthetic scroll 079',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('item-scroll_79')), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('desktop search and lock shortcuts work with reduced motion', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    await pump(tester, ThemeMode.dark, size: const Size(1280, 900));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('vault-search')),
    );
    expect(field.focusNode!.hasFocus, isTrue);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(controller.isUnlocked, isFalse);
    await tester.runAsync(
      () => controller.unlock(
        Uint8List.fromList(utf8.encode('NULL synthetic wrong master')),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .getSemantics(find.byKey(const ValueKey('auth-error')))
          .getSemanticsData()
          .flagsCollection
          .isLiveRegion,
      isTrue,
    );
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
