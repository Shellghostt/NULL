import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:integration_test/integration_test.dart';
import 'package:null_core/null_core.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:null_vault/main.dart' as app;
import 'package:null_vault/src/device_unlock.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const fixture = bool.fromEnvironment('NULL_M6_FIXTURE');
  const website = String.fromEnvironment(
    'NULL_M6_WEBSITE',
    defaultValue: 'https://null.example',
  );
  testWidgets(
    'real Android biometric key capsule and cancellation',
    (tester) async {
      if (!Platform.isAndroid || !fixture) {
        throw StateError('Requires the isolated Android fixture application.');
      }
      await tester.runAsync(() async {
        final directory = await getApplicationSupportDirectory();
        if (!directory.path
            .split('/')
            .contains('dev.shellghost.null_vault.m6test')) {
          throw StateError('Synthetic fixture application ID mismatch.');
        }
        for (final suffix in ['', '-wal', '-shm']) {
          final file = File(path.join(directory.path, 'vault.sqlite$suffix'));
          if (await file.exists()) await file.delete();
        }
        final store = await LocalVault.open(
          File(path.join(directory.path, 'vault.sqlite')),
        );
        final password = Uint8List.fromList(
          utf8.encode('NULL synthetic Android master'),
        );
        final created = await (await VaultCrypto.initialize()).createVault(
              'MMMMMMMMMMMMMMMMMMMMMM',
              password,
            ),
            bridge = DeviceUnlockBridge();
        try {
          if (await store.exists) {
            throw StateError(
              'Clear only the isolated fixture app before this test.',
            );
          }
          await store.initialize(created.header);
          final session = await store.unlock(password);
          await session.put(
            VaultItem(
              id: session.newRecordId(),
              type: 'login',
              title: 'Synthetic Android login',
              fields: {
                'website': website,
                'username': 'demo@null.example',
                'password': 'NULL-synthetic-autofill-password',
              },
            ),
          );
          final status = await bridge.status(created.header);
          if (status['available'] != true) {
            throw StateError(
              'Strong biometrics must be enrolled on the test device.',
            );
          }
          // Static phase labels contain no credentials or key material.
          debugPrint('M6_BIOMETRIC_ENROLL_READY');
          await bridge.enroll(created.header, session.createDeviceCapsule());
          if ((await bridge.status(created.header))['enrolled'] != true) {
            throw StateError('Biometric enrollment did not persist.');
          }
          store.lock();
          debugPrint('M6_BIOMETRIC_UNLOCK_READY');
          final capsule = await bridge.unlock(created.header);
          final reopened = await store.unlockDeviceCapsule(capsule);
          if (reopened.items.length != 1 || !capsule.every((v) => v == 0)) {
            throw StateError('Biometric capsule validation failed.');
          }
          store.lock();
          debugPrint('M6_BIOMETRIC_CANCEL_READY');
          var cancelled = false;
          final cancelledOperation = bridge
              .unlock(created.header)
              .then<void>(
                (bytes) {
                  bytes.fillRange(0, bytes.length, 0);
                  throw StateError(
                    'Cancellation must not release a device capsule.',
                  );
                },
                onError: (Object _) {
                  cancelled = true;
                },
              );
          await Future<void>.delayed(Duration.zero);
          await bridge.cancel();
          await cancelledOperation;
          if (!cancelled) {
            throw StateError('Cancellation did not reject the key operation.');
          }
          if (const bool.fromEnvironment('NULL_ENROLLMENT_CHANGE_TEST')) {
            final confirmation = File(
              path.join(directory.path, 'enrollment-change-confirmed'),
            );
            if (await confirmation.exists()) await confirmation.delete();
            debugPrint('ANDROID_ENROLLMENT_CHANGE_READY');
            final deadline = DateTime.now().add(const Duration(minutes: 8));
            while (!await confirmation.exists()) {
              if (DateTime.now().isAfter(deadline)) {
                throw StateError('Enrollment change confirmation timed out.');
              }
              await Future<void>.delayed(const Duration(milliseconds: 500));
            }
            await confirmation.delete();
            var rejected = false;
            try {
              final bytes = await bridge.unlock(created.header);
              bytes.fillRange(0, bytes.length, 0);
            } on PlatformException catch (error) {
              rejected =
                  error.code == 'device_invalidated' ||
                  error.code.startsWith('device_invalidated_');
            }
            if (!rejected) {
              throw StateError('Enrollment change did not invalidate the key.');
            }
            debugPrint('ANDROID_ENROLLMENT_INVALIDATION_PASSED');
          }
          await bridge.disable(created.header);
          var invalidated = false;
          try {
            final bytes = await bridge.unlock(created.header);
            bytes.fillRange(0, bytes.length, 0);
          } catch (_) {
            invalidated = true;
          }
          if (!invalidated) {
            throw StateError('Removed device key remained usable.');
          }
          if ((await bridge.status(created.header))['enrolled'] == true) {
            throw StateError('Invalidated key remained enabled.');
          }
          final passwordSession = await store.unlock(password);
          if (passwordSession.items.length != 1) {
            throw StateError('Master password fallback failed.');
          }
        } finally {
          password.fillRange(0, password.length, 0);
          await bridge.disable(created.header);
          await store.close();
          created.unlocked.dispose();
          created.recoveryKey.dispose();
        }
      });
      binding.reportData = {'androidIntegrationCheckCompleted': true};
    },
    skip: !fixture,
    timeout: const Timeout(Duration(minutes: 10)),
  );
  // Retain the production autofill entrypoint in this isolated test snapshot.
  if (!fixture) app.main;
}
