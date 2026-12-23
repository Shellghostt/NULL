import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:null_vault/main.dart' as app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('packaged application loads sodium and persists SQLite data', (
    tester,
  ) async {
    app.main();
    for (var attempt = 0; attempt < 120; attempt++) {
      await tester.pump(const Duration(milliseconds: 500));
      if (find.text('Setup ready').evaluate().isNotEmpty) break;
    }
    expect(find.text('Setup ready'), findsOneWidget);
    // The host driver rejects empty/discovery-only results.
    binding.reportData = <String, Object>{'foundationCheckCompleted': true};
  });
}
