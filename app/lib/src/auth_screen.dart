import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../design/vault_theme.dart';
import '../design/null_brand.dart';
import 'secure_clipboard.dart';
import 'secure_editing.dart';
import 'vault_documents.dart';

import 'package:go_router/go_router.dart';

import 'vault_controller.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.controller,
    required this.clipboard,
    required this.onTheme,
    required this.documents,
  });
  final VaultController controller;
  final SecureClipboard clipboard;
  final VoidCallback onTheme;
  final VaultDocuments documents;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _savedRecovery = false;
  bool _visible = false;
  int _generation = 0;
  VaultStage? _previousStage;
  @override
  void initState() {
    super.initState();
    _generation = widget.controller.viewGeneration;
    widget.controller.addListener(_changed);
    widget.documents.addListener(_changed);
  }

  void _changed() {
    if (_generation != widget.controller.viewGeneration) {
      _generation = widget.controller.viewGeneration;
      _password.clear();
      _confirmation.clear();
      _visible = false;
    }
    if (widget.controller.stage == VaultStage.recovery &&
        _previousStage != VaultStage.recovery) {
      _savedRecovery = false;
    }
    _previousStage = widget.controller.stage;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    widget.documents.removeListener(_changed);
    _password.clear();
    _confirmation.clear();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.controller.busy || !_form.currentState!.validate()) return;
    final password = Uint8List.fromList(utf8.encode(_password.text));
    _password.clear();
    _confirmation.clear();
    FocusScope.of(context).unfocus();
    if (widget.controller.stage == VaultStage.setup) {
      await widget.controller.prepareVault(password);
    } else {
      await widget.controller.unlock(password);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = VaultColors.of(context);
    final controller = widget.controller;
    final stage = controller.stage;
    final setup = stage == VaultStage.setup;
    final recovery = stage == VaultStage.recovery;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Row(
                children: [
                  const NullBrandIcon(size: 32),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'NULL',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton.outlined(
                    onPressed: widget.onTheme,
                    tooltip: 'Change colour theme',
                    icon: const Icon(Icons.brightness_6_outlined),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (stage == VaultStage.loading) ...[
                          const CircularProgressIndicator(),
                          const SizedBox(height: 24),
                          Text(
                            'Opening NULL',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ] else if (stage == VaultStage.failure) ...[
                          Text(
                            'Could not open NULL',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            controller.error ?? 'Close NULL and try again.',
                            style: TextStyle(color: c.muted),
                          ),
                          const SizedBox(height: 24),
                          FilledButton(
                            onPressed: controller.start,
                            child: const Text('Try again'),
                          ),
                        ] else if (recovery) ...[
                          const Icon(Icons.key_outlined, size: 36),
                          const SizedBox(height: 24),
                          Text(
                            'Save your recovery key',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 12),
                          if (controller.restoring)
                            Text(
                              'Restoring ${controller.restoreCount} items. This is the new local recovery key; your backup password stays unchanged.',
                            ),
                          Text(
                            'Keep this key somewhere safe. Recovery also needs your encrypted vault data. Losing both your password and this key makes recovery impossible.',
                            style: TextStyle(color: c.muted, height: 1.6),
                          ),
                          const SizedBox(height: 24),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: c.surface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: c.rule),
                            ),
                            child: Text(
                              controller.recoveryKey ?? '',
                              key: const ValueKey('recovery-key'),
                              style: secretStyle(context),
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.copy_outlined),
                            label: const Text('Copy recovery key'),
                            onPressed: controller.busy
                                ? null
                                : () async {
                                    final value = controller.recoveryKey;
                                    if (value == null) return;
                                    final copied = await widget.clipboard.copy(
                                      value,
                                    );
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            copied
                                                ? 'Copied. Clipboard clears after 30 seconds if unchanged.'
                                                : 'Could not copy. Try again.',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                          ),
                          const SizedBox(height: 16),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _savedRecovery,
                            onChanged: controller.busy
                                ? null
                                : (value) => setState(
                                    () => _savedRecovery = value ?? false,
                                  ),
                            title: const Text('I have saved this recovery key'),
                            controlAffinity: ListTileControlAffinity.leading,
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              key: const ValueKey('confirm-recovery'),
                              onPressed: !_savedRecovery || controller.busy
                                  ? null
                                  : controller.confirmRecovery,
                              child: Text(
                                controller.busy
                                    ? 'Saving vault…'
                                    : 'Create vault',
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: controller.busy ? null : controller.lock,
                            child: const Text('Start over'),
                          ),
                        ] else ...[
                          const Icon(Icons.lock_outline_rounded, size: 36),
                          const SizedBox(height: 24),
                          Text(
                            setup
                                ? 'Your vault starts here'
                                : 'Your vault is locked',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            setup
                                ? 'Create a master password. Your items stay encrypted on this device.'
                                : 'Enter your master password to open your items. Your vault is available offline.',
                            style: TextStyle(color: c.muted, height: 1.6),
                          ),
                          const SizedBox(height: 28),
                          Form(
                            key: _form,
                            child: Column(
                              children: [
                                SecureEditing(
                                  controller: _password,
                                  clipboard: widget.clipboard,
                                  allowCopy: false,
                                  child: TextFormField(
                                    key: const ValueKey('master-password'),
                                    controller: _password,
                                    contextMenuBuilder: (context, state) =>
                                        SecureEditing.menu(
                                          context,
                                          state,
                                          widget.clipboard,
                                          allowCopy: false,
                                        ),
                                    obscureText: !_visible,
                                    enableSuggestions: false,
                                    autocorrect: false,
                                    enableIMEPersonalizedLearning: false,
                                    autofillHints: const [],
                                    textInputAction: setup
                                        ? TextInputAction.next
                                        : TextInputAction.done,
                                    decoration: InputDecoration(
                                      labelText: 'Master password',
                                      suffixIcon: IconButton(
                                        tooltip: _visible
                                            ? 'Hide master password'
                                            : 'Show master password',
                                        onPressed: () => setState(
                                          () => _visible = !_visible,
                                        ),
                                        icon: Icon(
                                          _visible
                                              ? Icons.visibility_off_outlined
                                              : Icons.visibility_outlined,
                                        ),
                                      ),
                                    ),
                                    validator: (value) {
                                      if (value == null || value.isEmpty) {
                                        return 'Enter your master password.';
                                      }
                                      if (utf8.encode(value).length > 1024) {
                                        return 'Use a shorter master password.';
                                      }
                                      if (setup && value.runes.length < 15) {
                                        return 'Use at least 15 characters.';
                                      }
                                      return null;
                                    },
                                    onFieldSubmitted: setup
                                        ? null
                                        : (_) => _submit(),
                                  ),
                                ),
                                if (setup) ...[
                                  const SizedBox(height: 16),
                                  SecureEditing(
                                    controller: _confirmation,
                                    clipboard: widget.clipboard,
                                    allowCopy: false,
                                    child: TextFormField(
                                      key: const ValueKey('confirm-password'),
                                      controller: _confirmation,
                                      contextMenuBuilder: (context, state) =>
                                          SecureEditing.menu(
                                            context,
                                            state,
                                            widget.clipboard,
                                            allowCopy: false,
                                          ),
                                      obscureText: !_visible,
                                      enableSuggestions: false,
                                      autocorrect: false,
                                      enableIMEPersonalizedLearning: false,
                                      autofillHints: const [],
                                      decoration: const InputDecoration(
                                        labelText: 'Confirm master password',
                                      ),
                                      validator: (value) =>
                                          value != _password.text
                                          ? 'Passwords do not match.'
                                          : null,
                                      onFieldSubmitted: (_) => _submit(),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 24),
                                SizedBox(
                                  width: double.infinity,
                                  child: FilledButton(
                                    key: const ValueKey('open-vault'),
                                    onPressed: controller.busy ? null : _submit,
                                    child: Text(
                                      controller.busy
                                          ? 'Opening vault…'
                                          : setup
                                          ? 'Continue'
                                          : 'Unlock vault',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (!setup &&
                            !recovery &&
                            controller.biometricEnrolled) ...[
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: controller.busy
                                ? null
                                : controller.unlockBiometrics,
                            icon: const Icon(Icons.fingerprint),
                            label: const Text('Unlock with biometrics'),
                          ),
                        ],
                        if (setup) ...[
                          const SizedBox(height: 16),
                          TextButton.icon(
                            key: const ValueKey('restore-backup'),
                            onPressed: controller.busy
                                ? null
                                : () => context.push('/restore'),
                            icon: const Icon(Icons.restore),
                            label: const Text('Restore encrypted backup'),
                          ),
                          TextButton.icon(
                            onPressed: controller.busy || controller.syncBusy
                                ? null
                                : () => context.push('/join'),
                            icon: const Icon(Icons.cloud_sync_outlined),
                            label: const Text(
                              'Connect an existing cloud vault',
                            ),
                          ),
                        ],
                        if (widget.documents.message != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: Text(widget.documents.message!),
                          ),
                        if (controller.error != null &&
                            stage != VaultStage.failure) ...[
                          const SizedBox(height: 16),
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              controller.error!,
                              key: const ValueKey('auth-error'),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Encrypted on this device. Cloud sync is optional.',
                textAlign: TextAlign.center,
                style: TextStyle(color: c.muted, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
