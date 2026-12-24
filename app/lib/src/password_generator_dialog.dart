import 'package:material_ui/material_ui.dart';
import 'package:null_core/null_core.dart';

import '../design/vault_theme.dart';
import 'secure_clipboard.dart';
import 'vault_controller.dart';

class PasswordGeneratorDialog extends StatefulWidget {
  const PasswordGeneratorDialog({
    super.key,
    required this.controller,
    required this.clipboard,
    this.allowUse = true,
  });
  final VaultController controller;
  final SecureClipboard clipboard;
  final bool allowUse;
  @override
  State<PasswordGeneratorDialog> createState() =>
      _PasswordGeneratorDialogState();
}

class _PasswordGeneratorDialogState extends State<PasswordGeneratorDialog> {
  VaultPasswordGenerator? _generator;
  String? _value;
  String? _error;
  int _length = 24;
  bool _lower = true,
      _upper = true,
      _digits = true,
      _symbols = true,
      _visible = false;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_lockChanged);
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final generator = await VaultPasswordGenerator.initialize();
      if (mounted && widget.controller.isUnlocked) {
        _generator = generator;
        _generate();
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Generator unavailable. Try again.');
    }
  }

  void _lockChanged() {
    if (!widget.controller.isUnlocked) {
      _value = null;
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    }
  }

  void _generate() {
    if (!widget.controller.isUnlocked || _generator == null) return;
    widget.controller.touch();
    try {
      final value = _generator!.generate(
        length: _length,
        lowercase: _lower,
        uppercase: _upper,
        digits: _digits,
        symbols: _symbols,
      );
      setState(() {
        _value = value;
        _error = null;
      });
    } catch (_) {
      setState(() {
        _value = null;
        _error = 'Select at least one character group.';
      });
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_lockChanged);
    _value = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Generate password'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('$_length characters'),
            Slider(
              value: _length.toDouble(),
              min: 12,
              max: 128,
              divisions: 116,
              label: '$_length',
              onChanged: (value) {
                _length = value.round();
                _generate();
              },
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilterChip(
                  label: const Text('a–z'),
                  selected: _lower,
                  onSelected: (v) {
                    _lower = v;
                    _generate();
                  },
                ),
                FilterChip(
                  label: const Text('A–Z'),
                  selected: _upper,
                  onSelected: (v) {
                    _upper = v;
                    _generate();
                  },
                ),
                FilterChip(
                  label: const Text('0–9'),
                  selected: _digits,
                  onSelected: (v) {
                    _digits = v;
                    _generate();
                  },
                ),
                FilterChip(
                  label: const Text('Symbols'),
                  selected: _symbols,
                  onSelected: (v) {
                    _symbols = v;
                    _generate();
                  },
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              _value == null
                  ? 'Preparing…'
                  : _visible
                  ? _value!
                  : '••••••••••••••••',
              key: const ValueKey('generated-password'),
              style: secretStyle(context),
            ),
            Row(
              children: [
                IconButton(
                  tooltip: _visible
                      ? 'Hide generated password'
                      : 'Reveal generated password',
                  onPressed: _value == null
                      ? null
                      : () => setState(() => _visible = !_visible),
                  icon: Icon(
                    _visible
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                ),
                IconButton(
                  tooltip: 'Regenerate',
                  onPressed: _generate,
                  icon: const Icon(Icons.refresh),
                ),
                IconButton(
                  tooltip: 'Copy generated password',
                  onPressed: _value == null
                      ? null
                      : () async {
                          final copied = await widget.clipboard.copy(_value!);
                          if (mounted && widget.controller.isUnlocked) {
                            setState(
                              () => _error = copied
                                  ? 'Copied. Clears after 30 seconds if unchanged.'
                                  : 'Could not copy.',
                            );
                          }
                        },
                  icon: const Icon(Icons.copy_outlined),
                ),
              ],
            ),
            if (_error != null) Text(_error!),
            const SizedBox(height: 8),
            const Text(
              'Generated locally. Nothing is saved or copied until you choose an action.',
              style: TextStyle(fontSize: 13),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Close'),
      ),
      if (widget.allowUse)
        FilledButton(
          key: const ValueKey('use-generated-password'),
          onPressed: _value == null
              ? null
              : () => Navigator.of(context).pop(_value),
          child: const Text('Use password'),
        ),
    ],
  );
}
