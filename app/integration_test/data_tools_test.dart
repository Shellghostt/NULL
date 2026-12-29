import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:null_core/null_core.dart';
import 'package:null_vault/main.dart';
import 'package:null_vault/src/vault_controller.dart';
import 'package:null_vault/src/vault_documents.dart';

const _master = 'synthetic-master-password';
const _backupPassword = 'synthetic-backup-password';
const _newMaster = 'synthetic-restored-master';
const _seed = 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ';
const _realPicker = bool.fromEnvironment('NULL_REAL_DOCUMENT_PICKER_TEST');
const _fixtureName = String.fromEnvironment(
  'NULL_M3_FIXTURE_NAME',
  defaultValue: 'NULL_M3_fixture.csv',
);
const _csv =
    'name,url,username,password\nSynthetic CSV item,https://null.example,demo,synthetic-import-password\nSynthetic CSV item,https://null.example,demo,synthetic-import-password\n';
Uint8List _bytes(String value) => Uint8List.fromList(utf8.encode(value));

class _SyntheticDocuments extends VaultDocuments {
  _SyntheticDocuments()
    : super(backupName: _fixtureName.replaceAll('.csv', '.nullbackup'));
  late VaultController owner;
  Uint8List? exported;
  @override
  Future<void> choose(String kind) async {
    if (_realPicker && Platform.isAndroid) {
      debugPrint('M3_NATIVE_PICK_CSV');
      await super.choose(kind);
    } else {
      pending = VaultDocument('synthetic-$kind', kind);
    }
    owner.lock(); // Exercise the same lock handoff on all native platforms.
    notifyListeners();
  }

  @override
  Future<Uint8List> read(VaultDocument document) async =>
      document.handle.startsWith('content://')
      ? super.read(document)
      : document.kind == 'csv'
      ? _bytes(_csv)
      : Uint8List.fromList(exported!);
  @override
  Future<void> saveBackup(Uint8List archive) async {
    if (_realPicker && Platform.isAndroid) {
      debugPrint('M3_NATIVE_SAVE_BACKUP');
      await super.saveBackup(archive);
      if (message != 'Encrypted backup saved.') {
        throw const VaultToolsException();
      }
    }
    exported = Uint8List.fromList(archive);
    owner.lock();
    message = 'Encrypted backup saved.';
    notifyListeners();
  }

  @override
  void dispose() {
    exported?.fillRange(0, exported!.length, 0);
    exported = null;
    super.dispose();
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'native CSV preview, generator, TOTP and backup restore with lock handoff',
    (tester) async {
      late Directory directory;
      late VaultController source;
      VaultController? restored;
      final documents = _SyntheticDocuments();
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp(
          'null-data-tools-native-',
        );
        source = VaultController(
          openVault: () =>
              LocalVault.open(File('${directory.path}/source.sqlite')),
        );
        await source.start();
        await source.prepareVault(_bytes(_master));
        await source.confirmRecovery();
        await source.unlock(_bytes(_master));
      });
      documents.owner = source;
      Future<void> mount(VaultController controller) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [vaultControllerProvider.overrideWithValue(controller)],
            child: NullApp(documents: documents),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> until(bool Function() condition) async {
        final deadline = DateTime.now().add(const Duration(seconds: 30));
        while (!condition()) {
          if (DateTime.now().isAfter(deadline)) {
            fail('Synthetic UI operation timed out.');
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 30));
        }
      }

      Future<void> visible(Finder target, {bool lastScroller = false}) async {
        if (target.evaluate().isEmpty) {
          Finder? scroller;
          for (final key in [
            'item-editor-scroll',
            'restore-scroll',
            'tools-scroll',
            if (lastScroller) 'item-detail-scroll',
          ]) {
            final list = find.byKey(ValueKey(key));
            if (list.evaluate().isNotEmpty) {
              scroller = find
                  .descendant(of: list, matching: find.byType(Scrollable))
                  .first;
              break;
            }
          }
          scroller ??= lastScroller
              ? find.byType(Scrollable).last
              : find.byType(Scrollable).first;
          final state = tester.state<ScrollableState>(scroller);
          state.position.jumpTo(state.position.minScrollExtent);
          await tester.pump();
          await tester.scrollUntilVisible(target, 250, scrollable: scroller);
        }
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
      }

      Future<void> click(Finder target, VaultController controller) async {
        await visible(target);
        await tester.runAsync(() async {
          await tester.tap(target);
          await Future<void>.delayed(Duration.zero);
          final deadline = DateTime.now().add(const Duration(seconds: 30));
          while (controller.busy) {
            if (DateTime.now().isAfter(deadline)) {
              fail('Synthetic vault operation timed out.');
            }
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
        });
        await tester.pumpAndSettle();
      }

      Future<void> enter(String key, String text) async {
        final target = find.byKey(ValueKey(key));
        await visible(target);
        await tester.enterText(target, text);
        await tester.pump();
      }

      Future<void> unlock(VaultController controller, String password) async {
        await until(
          () => find
              .byKey(const ValueKey('master-password'))
              .evaluate()
              .isNotEmpty,
        );
        await enter('master-password', password);
        await click(find.byKey(const ValueKey('open-vault')), controller);
        expect(controller.isUnlocked, isTrue);
        await until(
          () => find.byKey(const ValueKey('new-item')).evaluate().isNotEmpty,
        );
      }

      Future<void> tools(VaultController controller) async {
        await click(find.text('Settings').last, controller);
        await click(find.byKey(const ValueKey('open-data-tools')), controller);
      }

      try {
        await mount(source);
        await tools(source);
        await click(find.byKey(const ValueKey('choose-csv')), source);
        await until(
          () =>
              source.stage == VaultStage.locked &&
              documents.pending?.kind == 'csv',
        );
        expect(source.stage, VaultStage.locked);
        await unlock(source, _master);
        await tools(source);
        await click(find.byKey(const ValueKey('load-csv')), source);
        await until(
          () => find
              .text('Chrome · 2 readable · 1 exact duplicates · 0 skipped')
              .evaluate()
              .isNotEmpty,
        );
        expect(find.text('synthetic-import-password'), findsNothing);
        await click(find.byKey(const ValueKey('import-csv')), source);
        await click(find.byKey(const ValueKey('confirm-csv-import')), source);
        expect(source.items.length, 1);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await click(find.byKey(const ValueKey('new-item')), source);
        await enter('item-title', 'Synthetic generated login');
        await click(find.byKey(const ValueKey('generate-password')), source);
        await until(
          () =>
              find
                  .byKey(const ValueKey('use-generated-password'))
                  .evaluate()
                  .isNotEmpty &&
              tester
                      .widget<FilledButton>(
                        find.byKey(const ValueKey('use-generated-password')),
                      )
                      .onPressed !=
                  null,
        );
        await click(
          find.byKey(const ValueKey('use-generated-password')),
          source,
        );
        await enter('field-totp', _seed);
        await click(find.byKey(const ValueKey('save-item')), source);
        await until(
          () =>
              find
                  .byKey(const ValueKey('detail-title'))
                  .evaluate()
                  .isNotEmpty &&
              tester
                      .widget<Text>(find.byKey(const ValueKey('detail-title')))
                      .data ==
                  'Synthetic generated login',
        );
        expect(source.items.length, 2);
        expect(
          source.items
              .singleWhere((item) => item.title == 'Synthetic generated login')
              .fields['totp'],
          _seed,
        );
        expect(
          source.items
              .singleWhere((item) => item.title == 'Synthetic generated login')
              .fields['password']!
              .length,
          24,
        );
        await visible(
          find.byKey(const ValueKey('totp-code')),
          lastScroller: true,
        );
        expect(
          tester.widget<Text>(find.byKey(const ValueKey('totp-code'))).data,
          '••••••',
        );
        await click(find.byTooltip('Reveal authenticator code'), source);
        expect(
          RegExp(r'^\d{6}$').hasMatch(
            tester.widget<Text>(find.byKey(const ValueKey('totp-code'))).data!,
          ),
          isTrue,
        );
        await click(find.byKey(const ValueKey('lock-vault')), source);
        expect(find.byKey(const ValueKey('totp-code')), findsNothing);
        await unlock(source, _master);
        await tools(source);
        await enter('backup-password', _backupPassword);
        await enter('confirm-backup-password', _backupPassword);
        await click(find.byKey(const ValueKey('export-backup')), source);
        await until(() => documents.exported != null);
        expect(source.stage, VaultStage.locked);
        expect(
          utf8.decode(documents.exported!).contains('Synthetic CSV item'),
          isFalse,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() async {
          await source.shutdown();
          restored = VaultController(
            openVault: () =>
                LocalVault.open(File('${directory.path}/restored.sqlite')),
          );
          await restored!.start();
        });
        final destination = restored!;
        documents.owner = destination;
        documents.pending = const VaultDocument('synthetic-backup', 'backup');
        await mount(destination);
        await click(find.byKey(const ValueKey('restore-backup')), destination);
        await click(find.byKey(const ValueKey('load-backup')), destination);
        await until(
          () => find
              .byKey(const ValueKey('restore-backup-password'))
              .evaluate()
              .isNotEmpty,
        );
        await enter('restore-backup-password', _backupPassword);
        await enter('restore-master-password', _newMaster);
        await enter('restore-confirm-password', _newMaster);
        await click(
          find.byKey(const ValueKey('authenticate-backup')),
          destination,
        );
        expect(destination.stage, VaultStage.recovery);
        expect(destination.restoreCount, 2);
        await until(
          () =>
              find.byKey(const ValueKey('recovery-key')).evaluate().isNotEmpty,
        );
        await click(find.byType(CheckboxListTile), destination);
        await click(
          find.byKey(const ValueKey('confirm-recovery')),
          destination,
        );
        await unlock(destination, _newMaster);
        expect(destination.items.length, 2);
        expect(
          destination.items
              .singleWhere((item) => item.title == 'Synthetic generated login')
              .fields['totp'],
          _seed,
        );
        expect(
          destination.items
              .singleWhere((item) => item.title == 'Synthetic CSV item')
              .fields['password'],
          'synthetic-import-password',
        );
        destination.lock();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() async {
          await destination.shutdown();
          restored = VaultController(
            openVault: () =>
                LocalVault.open(File('${directory.path}/restored.sqlite')),
          );
          await restored!.start();
          await restored!.unlock(_bytes(_newMaster));
        });
        expect(restored!.isUnlocked, isTrue);
        expect(restored!.items.length, 2);
        expect(
          restored!.items
              .singleWhere((item) => item.title == 'Synthetic CSV item')
              .fields['password'],
          'synthetic-import-password',
        );
        expect(
          restored!.items
              .singleWhere((item) => item.title == 'Synthetic generated login')
              .fields['totp'],
          _seed,
        );
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        documents.dispose();
        await tester.runAsync(() async {
          await source.shutdown();
          await restored?.shutdown();
          await directory.delete(recursive: true);
        });
      }
      binding.reportData = {'dataToolsUiCheckCompleted': true};
    },
  );
}
