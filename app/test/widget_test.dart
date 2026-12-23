import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:null_core/null_core.dart';
import 'package:null_vault/main.dart';
import 'package:null_vault/src/vault_controller.dart';

import 'vault_controller_test.dart' show ManualTimer;

Uint8List _bytes(String value) => Uint8List.fromList(utf8.encode(value));
Future<void> _fonts() async {
  for (final entry in {
    'HostGrotesk': 'assets/fonts/HostGrotesk.ttf',
    'AtkinsonMono': 'assets/fonts/AtkinsonHyperlegibleMono.ttf',
    'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
  }.entries) {
    final loader = FontLoader(entry.key)..addFont(rootBundle.load(entry.value));
    await loader.load();
  }
}

void main() {
  late Directory directory;
  late VaultController controller;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('null-widget-');
    controller = VaultController(
      openVault: () => LocalVault.open(File('${directory.path}/vault.sqlite')),
      timerFactory: (duration, callback) => ManualTimer(callback),
    );
    await controller.start();
  });
  tearDown(() async {
    await controller.shutdown();
    await directory.delete(recursive: true);
  });
  Future<void> seed() async {
    await controller.prepareVault(_bytes('synthetic-master-password'));
    await controller.confirmRecovery();
    await controller.unlock(_bytes('synthetic-master-password'));
    for (final folder in ['Personal', 'Work']) {
      await controller.save(
        VaultItem(id: folder.toLowerCase(), type: 'folder', title: folder),
      );
    }
    final records = [
      ('mail', 'Mailroom', 'login', true, 'personal'),
      ('cloud', 'Cloud desk', 'login', true, 'work'),
      ('notebook', 'Notebook', 'login', false, 'personal'),
      ('runner', 'Build runner', 'apiKey', false, 'work'),
      ('studio', 'Studio notes', 'note', true, 'personal'),
      ('server', 'Home server', 'sshKey', false, 'personal'),
      ('reading', 'Reading list', 'note', false, 'personal'),
      ('calendar', 'Shared calendar', 'login', false, 'work'),
    ];
    for (final (id, title, type, favourite, folder) in records) {
      await controller.save(
        VaultItem(
          id: id,
          type: type,
          title: title,
          folderId: folder,
          favourite: favourite,
          tags: [folder],
          fields: switch (type) {
            'login' => {
              'username': 'demo@null.example',
              'password': 'synthetic-display-secret',
              'website': '$id.null.example',
              'note': 'Synthetic account for this preview.',
            },
            'note' => {'note': 'Synthetic notes for this preview.'},
            'apiKey' => {'apiKey': 'synthetic-api-value'},
            _ => {'privateKey': 'Synthetic SSH key text'},
          },
        ),
      );
    }
  }

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    ThemeMode mode = ThemeMode.dark,
    GlobalKey? capture,
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(
      RepaintBoundary(
        key: capture,
        child: ProviderScope(
          overrides: [vaultControllerProvider.overrideWithValue(controller)],
          child: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(scale),
            ),
            child: NullApp(initialTheme: mode),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('setup is real and startup errors stay redacted', (tester) async {
    await pump(tester);
    expect(find.text('Your vault starts here'), findsOneWidget);
    expect(find.byKey(const ValueKey('master-password')), findsOneWidget);
    final broken = VaultController(
      openVault: () async => throw StateError('synthetic-native-detail'),
    );
    await tester.runAsync(broken.start);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [vaultControllerProvider.overrideWithValue(broken)],
        child: const NullApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not open NULL'), findsOneWidget);
    expect(find.textContaining('synthetic-native-detail'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await broken.shutdown();
  });
  testWidgets(
    'reference widget home, desktop panes and both themes render without errors',
    (tester) async {
      await tester.runAsync(() async {
        await _fonts();
        await seed();
      });
      for (final mode in [ThemeMode.dark, ThemeMode.light]) {
        for (final entry in {
          'phone': const Size(390, 844),
          'desktop': const Size(1440, 900),
        }.entries) {
          final key = GlobalKey();
          await pump(tester, size: entry.value, mode: mode, capture: key);
          expect(tester.takeException(), isNull);
          if (entry.key == 'phone') {
            expect(find.text('Your vault'), findsOneWidget);
            expect(find.text('Pinned items'), findsOneWidget);
          } else {
            expect(find.text('All items'), findsNWidgets(2));
            expect(find.byKey(const ValueKey('detail-title')), findsOneWidget);
          }
          await tester.runAsync(() async {
            final boundary =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 1);
            final data = await image.toByteData(format: ImageByteFormat.png);
            final output = File(
              'build/test-previews/${entry.key}-${mode.name}.png',
            );
            await output.parent.create(recursive: true);
            await output.writeAsBytes(data!.buffer.asUint8List());
            image.dispose();
          });
        }
      }
      await pump(tester, size: const Size(320, 844), scale: 2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'phone folders can be opened, renamed and deleted without losing children',
    (tester) async {
      await tester.runAsync(seed);
      await pump(tester);
      await tester.tap(find.text('Folders').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('folder-options-personal')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('item-title')),
        'Renamed folder',
      );
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('save-item')));
        final deadline = DateTime.now().add(const Duration(seconds: 10));
        while (controller.busy) {
          if (DateTime.now().isAfter(deadline)) {
            fail('Folder save timed out');
          }
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      expect(find.text('Renamed folder'), findsOneWidget);
      final delete = find.text('Delete folder');
      await tester.ensureVisible(delete);
      await tester.runAsync(() => tester.tap(delete));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Delete').last);
        await Future<void>.delayed(Duration.zero);
        final deadline = DateTime.now().add(const Duration(seconds: 10));
        while (controller.busy) {
          if (DateTime.now().isAfter(deadline)) {
            fail('Folder delete timed out');
          }
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      expect(controller.items.any((item) => item.id == 'personal'), isFalse);
      expect(
        controller.items.singleWhere((item) => item.id == 'mail').folderId,
        isNull,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'phone navigation, masked secrets, editor and lock use the stored items',
    (tester) async {
      await tester.runAsync(seed);
      await pump(tester);
      await tester.tap(find.text('All your saved items'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('item-mail')));
      await tester.tap(find.byKey(const ValueKey('item-mail')));
      await tester.pumpAndSettle();
      expect(find.text('synthetic-display-secret'), findsNothing);
      await tester.tap(find.byTooltip('Reveal Password'));
      await tester.pumpAndSettle();
      expect(find.text('synthetic-display-secret'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('new-item')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('item-title')),
        'Synthetic new login',
      );
      await tester.enterText(
        find.byKey(const ValueKey('field-password')),
        'synthetic-editor-password',
      );
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('save-item')));
        final deadline = DateTime.now().add(const Duration(seconds: 10));
        while (controller.busy) {
          if (DateTime.now().isAfter(deadline)) fail('Save did not complete');
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      expect(
        controller.items.any((item) => item.title == 'Synthetic new login'),
        isTrue,
      );
      await tester.tap(find.byKey(const ValueKey('lock-vault')));
      await tester.pumpAndSettle();
      expect(find.text('Your vault is locked'), findsOneWidget);
      expect(find.text('synthetic-display-secret'), findsNothing);
      expect(controller.items, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
