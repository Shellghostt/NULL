import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:null_core/null_core.dart';
import 'package:null_vault/main.dart';

void main() {
  testWidgets(
    'reports readiness and explains this preview cannot store passwords',
    (tester) async {
      await tester.pumpWidget(
        NullApp(check: () async => const FoundationReport('test-native', true)),
      );
      await tester.pumpAndSettle();
      expect(find.text('NULL'), findsOneWidget);
      expect(find.text('Setup ready'), findsOneWidget);
      expect(
        find.text('Password storage is not available in this preview.'),
        findsOneWidget,
      );
      expect(find.byType(EditableText), findsNothing);
    },
  );

  testWidgets('shows a safe error instead of native exception contents', (
    tester,
  ) async {
    await tester.pumpWidget(
      NullApp(check: () async => throw StateError('synthetic internal detail')),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Setup could not finish. Close NULL and try again.'),
      findsOneWidget,
    );
    expect(find.textContaining('synthetic internal detail'), findsNothing);
  });
}
