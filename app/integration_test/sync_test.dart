import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../../packages/core/test/support/sync_scenario.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const port = int.fromEnvironment('NULL_SYNC_BOOTSTRAP_PORT');
  testWidgets(
    'native HTTPS sync with synthetic independent device stores',
    (tester) async {
      await tester.runAsync(
        () => liveSyncScenario(Uri.parse('http://127.0.0.1:$port/fixture')),
      );
      binding.reportData = {'syncCheckCompleted': true};
    },
    skip: port == 0,
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
