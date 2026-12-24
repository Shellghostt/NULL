import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:null_core/null_core.dart';

import '../design/vault_theme.dart';
import 'secure_clipboard.dart';
import 'vault_controller.dart';

class TotpCode extends StatefulWidget {
  const TotpCode({
    super.key,
    required this.input,
    required this.controller,
    required this.clipboard,
  });
  final String input;
  final VaultController controller;
  final SecureClipboard clipboard;
  @override
  State<TotpCode> createState() => _TotpCodeState();
}

class _TotpCodeState extends State<TotpCode> {
  Timer? _timer;
  bool _revealed = false;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  void _changed() {
    if (!widget.controller.isUnlocked) {
      _revealed = false;
      _timer?.cancel();
    }
  }

  @override
  void didUpdateWidget(covariant TotpCode oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.input != widget.input) {
      _revealed = false;
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    TotpConfig config;
    try {
      config = TotpConfig.parse(widget.input);
    } catch (_) {
      return const Text(
        'Authenticator settings unavailable. Edit this item to correct them.',
      );
    }
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Authenticator code'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  _revealed && widget.controller.isUnlocked
                      ? config.codeAt(now)
                      : '•' * config.digits,
                  key: const ValueKey('totp-code'),
                  style: secretStyle(context).copyWith(fontSize: 28),
                ),
              ),
              IconButton(
                tooltip: _revealed
                    ? 'Hide authenticator code'
                    : 'Reveal authenticator code',
                onPressed: () {
                  widget.controller.touch();
                  setState(() => _revealed = !_revealed);
                  _timer?.cancel();
                  if (_revealed) {
                    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
                      if (context.mounted && widget.controller.isUnlocked) {
                        setState(() {});
                      } else {
                        _timer?.cancel();
                      }
                    });
                  }
                },
                icon: Icon(
                  _revealed
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
              IconButton(
                tooltip: 'Copy authenticator code',
                onPressed: !_revealed
                    ? null
                    : () async {
                        widget.controller.touch();
                        final copied = await widget.clipboard.copy(
                          config.codeAt(
                            DateTime.now().millisecondsSinceEpoch ~/ 1000,
                          ),
                        );
                        if (context.mounted && widget.controller.isUnlocked) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                copied
                                    ? 'Code copied. Clipboard clears if unchanged.'
                                    : 'Could not copy code.',
                              ),
                            ),
                          );
                        }
                      },
                icon: const Icon(Icons.copy_outlined),
              ),
            ],
          ),
          Text(
            _revealed
                ? 'Changes in ${config.remainingAt(now)}s · Uses device clock'
                : 'Uses device clock · Reveal when needed',
            style: TextStyle(
              color: VaultColors.of(context).muted,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}
