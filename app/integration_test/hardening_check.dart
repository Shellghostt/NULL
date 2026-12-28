import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:integration_test/integration_test.dart';
import 'package:null_core/null_core.dart';
import 'package:null_vault/main.dart';
import 'package:null_vault/src/vault_controller.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    '1000 encrypted items: profile scrolling, search, unlock and lock',
    (tester) async {
      if (!Platform.isAndroid ||
          !kProfileMode ||
          !const bool.fromEnvironment('NULL_M7_FIXTURE')) {
        throw StateError('Requires the isolated profile benchmark APK.');
      }
      final directory = await getApplicationSupportDirectory();
      if (!directory.path
          .split('/')
          .contains('dev.shellghost.null_vault.m7test')) {
        throw StateError(
          'Refusing benchmark outside the isolated application.',
        );
      }
      final file = File('${directory.path}/benchmark.sqlite');
      for (final suffix in ['', '-wal', '-shm']) {
        final owned = File('${file.path}$suffix');
        if (await owned.exists()) await owned.delete();
      }
      Uint8List password() =>
          Uint8List.fromList(utf8.encode('NULL synthetic benchmark master'));
      final created = await (await VaultCrypto.initialize()).createVault(
        'BBBBBBBBBBBBBBBBBBBBBB',
        password(),
      );
      final seed = await LocalVault.open(file);
      final seedClock = Stopwatch()..start();
      try {
        await seed.initializeCreated(created, [
          for (var index = 0; index < 1000; index++)
            VaultItem(
              id: 'benchmark_$index',
              type: 'login',
              title: 'Synthetic login ${index.toString().padLeft(4, '0')}',
              fields: {
                'username': 'demo$index@null.example',
                'password': 'NULL-synthetic-benchmark-password',
                'website': 'https://site$index.null.example',
              },
              tags: const ['synthetic'],
              favourite: index % 100 == 0,
            ),
        ]);
      } finally {
        await seed.close();
        created.unlocked.dispose();
        created.recoveryKey.dispose();
      }
      seedClock.stop();
      final controller = VaultController(
        openVault: () => LocalVault.open(file),
      );
      final frames = <FrameTiming>[];
      bool collecting = false;
      void timings(List<FrameTiming> batch) {
        if (collecting) frames.addAll(batch);
      }

      SchedulerBinding.instance.addTimingsCallback(timings);
      try {
        await controller.start();
        final unlockClock = Stopwatch()..start();
        if (!await controller.unlock(password())) {
          throw StateError('Synthetic unlock failed.');
        }
        unlockClock.stop();
        if (controller.items.length != 1000) {
          throw StateError('Benchmark item count mismatch.');
        }
        await tester.pumpWidget(
          ProviderScope(
            overrides: [vaultControllerProvider.overrideWithValue(controller)],
            child: const NullApp(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('All your saved items'));
        await tester.pumpAndSettle();
        final list = find.byKey(const ValueKey('vault-item-list'));
        if (list.evaluate().length != 1) {
          throw StateError('Benchmark list unavailable.');
        }
        // Warm text, shaders and list layout before measuring steady-state frames.
        for (var pass = 0; pass < 6; pass++) {
          await tester.fling(list, Offset(0, pass.isEven ? -700 : 700), 1800);
          await tester.pumpAndSettle();
        }
        await Future<void>.delayed(const Duration(seconds: 1));
        frames.clear();
        collecting = true;
        for (var pass = 0; pass < 16; pass++) {
          await tester.fling(list, Offset(0, pass.isEven ? -700 : 700), 1800);
          await tester.pumpAndSettle();
        }
        await Future<void>.delayed(const Duration(seconds: 1));
        collecting = false;
        final searchClock = Stopwatch()..start();
        // IntegrationTest's unregistered TestTextInput uses client -1, which
        // only debug builds accept. Feed the real EditableText input handler
        // in profile mode; this measures filter/render latency, not the IME.
        final editable = tester.state<EditableTextState>(
          find.descendant(
            of: find.byKey(const ValueKey('vault-search')),
            matching: find.byType(EditableText),
          ),
        );
        editable.updateEditingValue(
          const TextEditingValue(
            text: 'Synthetic login 0999',
            selection: TextSelection.collapsed(offset: 20),
          ),
        );
        await tester.pumpAndSettle();
        searchClock.stop();
        if (find
                .byKey(const ValueKey('item-benchmark_999'))
                .evaluate()
                .length !=
            1) {
          final field = tester.widget<TextField>(
            find.byKey(const ValueKey('vault-search')),
          );
          throw StateError(
            'Synthetic search failed: unlocked=${controller.isUnlocked}, matches=${controller.search('Synthetic login 0999').length}, queryApplied=${field.controller?.text == 'Synthetic login 0999'}, lists=${list.evaluate().length}.',
          );
        }
        final lockClock = Stopwatch()..start();
        controller.lock();
        await tester.pumpAndSettle();
        lockClock.stop();
        if (controller.items.isNotEmpty ||
            find
                .byKey(const ValueKey('vault-item-list'))
                .evaluate()
                .isNotEmpty) {
          throw StateError('Lock retained the vault view.');
        }
        int p95(Iterable<int> input) {
          final sorted = input.toList()..sort();
          return sorted[(sorted.length * .95).ceil() - 1];
        }

        if (frames.length < 120) {
          throw StateError('Insufficient rendered scrolling frames.');
        }
        final missed = frames
            .where((frame) => frame.totalSpan.inMicroseconds > 16700)
            .length;
        final metrics = <String, Object>{
          'itemCount': 1000,
          'profileMode': true,
          'frameCount': frames.length,
          'budgetMicroseconds': 16700,
          'missedFrames': missed,
          'withinBudgetFraction': (frames.length - missed) / frames.length,
          'buildP95Microseconds': p95(
            frames.map((f) => f.buildDuration.inMicroseconds),
          ),
          'rasterP95Microseconds': p95(
            frames.map((f) => f.rasterDuration.inMicroseconds),
          ),
          'totalP95Microseconds': p95(
            frames.map((f) => f.totalSpan.inMicroseconds),
          ),
          'pipelineMissedFrames': frames
              .where(
                (f) =>
                    math.max(
                      f.buildDuration.inMicroseconds,
                      f.rasterDuration.inMicroseconds,
                    ) >
                    16700,
              )
              .length,
          'seedMilliseconds': seedClock.elapsedMilliseconds,
          'unlockMilliseconds': unlockClock.elapsedMilliseconds,
          'searchMilliseconds': searchClock.elapsedMilliseconds,
          'lockMilliseconds': lockClock.elapsedMilliseconds,
        };
        binding.reportData = {
          'hardeningCheckCompleted': true,
          'metrics': metrics,
        };
      } finally {
        collecting = false;
        SchedulerBinding.instance.removeTimingsCallback(timings);
        await tester.pumpWidget(const SizedBox.shrink());
        await controller.shutdown();
        for (final suffix in ['', '-wal', '-shm']) {
          final owned = File('${file.path}$suffix');
          if (await owned.exists()) await owned.delete();
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
