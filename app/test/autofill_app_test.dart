import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:null_core/null_core.dart';
import 'package:null_vault/src/autofill_app.dart';
import 'package:null_vault/src/secure_clipboard.dart';
import 'package:null_vault/src/vault_controller.dart';

import 'vault_controller_test.dart' show ManualTimer;

void main() {
  testWidgets(
    'approval uses the active navigator, locks before filling and closes on background lock',
    (tester) async {
      await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('null-fill-consent-');
        final c = VaultController(
          openVault: () => LocalVault.open(File('${dir.path}/vault.sqlite')),
          timerFactory: (_, callback) => ManualTimer(callback),
        );
        var completed = 0;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SecureClipboard.channel,
          (call) async => call.method == 'getPrivacyStatus'
              ? {'screenshotsBlocked': true}
              : null,
        );
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('null/autofill_request'),
          (call) async {
            if (call.method == 'getRequest') {
              return {
                'package': 'com.example.fixture',
                'certificate': 'a' * 64,
                'browser': false,
                'host': null,
                'websiteVerified': false,
              };
            }
            if (call.method == 'complete') {
              final args = call.arguments as Map;
              if (args['username'] == 'synthetic-user' &&
                  args['password'] == 'synthetic-fill-password' &&
                  !c.isUnlocked) {
                completed++;
              }
              return true;
            }
            return null;
          },
        );
        Uint8List password() =>
            Uint8List.fromList(utf8.encode('NULL synthetic autofill master'));
        try {
          await c.start();
          await c.prepareVault(password());
          await c.confirmRecovery();
          await c.unlock(password());
          await c.save(
            VaultItem(
              id: c.newItemId(),
              type: 'login',
              title: 'Synthetic fill entry',
              fields: {
                'username': 'synthetic-user',
                'password': 'synthetic-fill-password',
              },
            ),
          );
          await tester.pumpWidget(AutofillApp(controller: c));
          await tester.pumpAndSettle();
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pumpAndSettle();
          expect(find.text('Synthetic fill entry'), findsNothing);
          await tester.tap(find.byType(CheckboxListTile));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Synthetic fill entry'));
          await tester.pumpAndSettle();
          expect(find.text('Approve this signed application?'), findsOneWidget);
          expect(completed, 0);
          await tester.tap(find.text('Approve and fill'));
          for (var attempt = 0; attempt < 100 && completed == 0; attempt++) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            await tester.pump();
          }
          await tester.pumpAndSettle();
          expect(completed, 1);
          expect(c.isUnlocked, isFalse);
          await c.unlock(password());
          await c.save(c.items.single.copyWith(autofill: null));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Synthetic fill entry'));
          await tester.pumpAndSettle();
          expect(find.text('Approve this signed application?'), findsOneWidget);
          c.lock();
          await tester.pumpAndSettle();
          expect(find.text('Approve this signed application?'), findsNothing);
          expect(completed, 1);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        } finally {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SecureClipboard.channel,
            null,
          );
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            const MethodChannel('null/autofill_request'),
            null,
          );
          await c.shutdown();
          await dir.delete(recursive: true);
        }
      });
    },
  );
}
