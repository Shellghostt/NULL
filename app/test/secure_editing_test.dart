import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:null_vault/src/secure_clipboard.dart';
import 'package:null_vault/src/secure_editing.dart';

import 'vault_controller_test.dart' show ManualTimer;

void main() {
  testWidgets(
    'keyboard copy and cut use expiring clipboard; master copy disabled',
    (tester) async {
      String? current;
      final clipboard = SecureClipboard(
        write: (text) async => current = text,
        read: () async => current,
        timerFactory: (_, callback) => ManualTimer(callback),
      );
      final text = TextEditingController(text: 'synthetic-editor-text');
      Future<void> pump(bool allowCopy) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SecureEditing(
                controller: text,
                clipboard: clipboard,
                allowCopy: allowCopy,
                child: TextField(
                  controller: text,
                  contextMenuBuilder: (context, state) => SecureEditing.menu(
                    context,
                    state,
                    clipboard,
                    allowCopy: allowCopy,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byType(TextField));
        text.selection = TextSelection(
          baseOffset: 0,
          extentOffset: text.text.length,
        );
        await tester.pump();
      }

      Future<void> shortcut(LogicalKeyboardKey key) async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(key);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
      }

      await pump(true);
      await shortcut(LogicalKeyboardKey.keyC);
      expect(current, 'synthetic-editor-text');
      await clipboard.clearOwned();
      expect(current, '');
      await shortcut(LogicalKeyboardKey.keyX);
      expect(current, 'synthetic-editor-text');
      expect(text.text, '');
      text.text = 'synthetic-master-input';
      await pump(false);
      await shortcut(LogicalKeyboardKey.keyC);
      expect(current, 'synthetic-editor-text');
      await tester.pumpWidget(const SizedBox.shrink());
      text.dispose();
      clipboard.dispose();
    },
  );
}
