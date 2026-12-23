import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'secure_clipboard.dart';

/// Route keyboard and toolbar copies through the same expiring clipboard.
class SecureEditing extends StatelessWidget {
  const SecureEditing({
    super.key,
    required this.controller,
    required this.clipboard,
    required this.child,
    this.onCut,
    this.allowCopy = true,
  });
  final TextEditingController controller;
  final SecureClipboard clipboard;
  final Widget child;
  final VoidCallback? onCut;
  final bool allowCopy;

  static Future<void> copySelection(
    TextEditingController controller,
    SecureClipboard clipboard, {
    bool cut = false,
    VoidCallback? onCut,
  }) async {
    final before = controller.value;
    final selection = before.selection;
    if (!selection.isValid || selection.isCollapsed) return;
    if (await clipboard.copy(selection.textInside(before.text)) &&
        cut &&
        controller.value == before) {
      controller.value = TextEditingValue(
        text:
            selection.textBefore(before.text) +
            selection.textAfter(before.text),
        selection: TextSelection.collapsed(offset: selection.start),
      );
      onCut?.call();
    }
  }

  static Widget menu(
    BuildContext context,
    EditableTextState state,
    SecureClipboard clipboard, {
    bool allowCopy = true,
    VoidCallback? onCut,
  }) {
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: state.contextMenuAnchors,
      buttonItems: [
        for (final item in state.contextMenuButtonItems)
          if (item.type != ContextMenuButtonType.copy &&
              item.type != ContextMenuButtonType.cut)
            item
          else if (allowCopy)
            item.copyWith(
              onPressed: () {
                state.hideToolbar();
                unawaited(
                  copySelection(
                    state.widget.controller,
                    clipboard,
                    cut: item.type == ContextMenuButtonType.cut,
                    onCut: onCut,
                  ),
                );
              },
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      CopySelectionTextIntent: CallbackAction<CopySelectionTextIntent>(
        onInvoke: (intent) {
          if (allowCopy) {
            unawaited(
              copySelection(
                controller,
                clipboard,
                cut: intent.collapseSelection,
                onCut: onCut,
              ),
            );
          }
          return null;
        },
      ),
    },
    child: child,
  );
}
