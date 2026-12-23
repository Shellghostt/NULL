import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:null_core/null_core.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native vault crypto lifecycle and background KDF', (
    tester,
  ) async {
    await tester.runAsync(() async {
      Uint8List input(String value) => Uint8List.fromList(utf8.encode(value));
      final crypto = await VaultCrypto.initialize();
      final timer = Stopwatch()..start();
      final created = await crypto.createVault(
        'native-synthetic',
        input('synthetic-password-A'),
      );
      final createMs = timer.elapsedMilliseconds;
      addTearDown(created.unlocked.dispose);
      addTearDown(created.recoveryKey.dispose);
      final record = created.unlocked.sealRecord(
        'one',
        'login',
        input('synthetic native payload'),
      );
      timer.reset();
      final reopened = await crypto.unlock(
        VaultHeader.decode(created.header.encode()),
        input('synthetic-password-A'),
      );
      final unlockMs = timer.elapsedMilliseconds;
      addTearDown(reopened.dispose);
      expect(
        reopened.openRecord(record, 'one', 'login'),
        input('synthetic native payload'),
      );
      await expectLater(
        crypto.unlock(created.header, input('synthetic-wrong')),
        throwsA(isA<VaultCryptoException>()),
      );
      expect(
        () => reopened.openRecord(record, 'different', 'login'),
        throwsA(isA<VaultCryptoException>()),
      );
      final changed = await reopened.changePassword(
        created.header,
        input('synthetic-password-B'),
      );
      final recovered = crypto.recover(changed, created.recoveryKey);
      addTearDown(recovered.dispose);
      expect(
        recovered.openRecord(
          EncryptedRecord.decode(record.encode()),
          'one',
          'login',
        ),
        input('synthetic native payload'),
      );
      reopened.dispose();
      expect(
        () => reopened.openRecord(record, 'one', 'login'),
        throwsA(isA<VaultCryptoException>()),
      );
      binding.reportData = <String, Object>{
        'cryptoCheckCompleted': true,
        'createMilliseconds': createMs,
        'unlockMilliseconds': unlockMs,
      };
    });
  });
}
