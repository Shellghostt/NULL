import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'dart:io';

import 'package:null_core/null_core.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('packaged application loads sodium and persists SQLite data', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final directory = await Directory.systemTemp.createTemp(
        'null-native-probe-',
      );
      try {
        final report = await checkFoundation(
          File('${directory.path}/foundation.sqlite'),
        );
        expect(report.storageReady, isTrue);
        expect(report.sodiumVersion, isNotEmpty);
      } finally {
        await directory.delete(recursive: true);
      }
    });
    // The host driver rejects empty/discovery-only results.
    binding.reportData = <String, Object>{'foundationCheckCompleted': true};
  });
}
