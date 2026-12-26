import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:null_core/null_core.dart';

import '../design/vault_theme.dart';
import 'secure_clipboard.dart';
import 'secure_editing.dart';
import 'vault_controller.dart';

class SyncScreen extends StatefulWidget {
  const SyncScreen({
    super.key,
    required this.controller,
    required this.clipboard,
    this.join = false,
  });
  final VaultController controller;
  final SecureClipboard clipboard;
  final bool join;
  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  final _form = GlobalKey<FormState>();
  final _origin = TextEditingController(),
      _vaultId = TextEditingController(),
      _password = TextEditingController(),
      _newPassword = TextEditingController(),
      _confirmation = TextEditingController(),
      _root = TextEditingController(),
      _grant = TextEditingController();
  late String _mode;
  bool _trusted = false;
  String? _message;
  @override
  void initState() {
    super.initState();
    _mode = widget.join ? 'join' : 'signin';
    widget.controller.addListener(_changed);
    if (!widget.join) unawaited(_load());
  }

  Future<void> _load() async {
    await widget.controller.loadSyncState();
    if (mounted && _origin.text.isEmpty) {
      _origin.text = widget.controller.syncState?.origin.toString() ?? '';
    }
  }

  void _clearSecrets() {
    for (final controller in [
      _password,
      _newPassword,
      _confirmation,
      _root,
      _grant,
    ]) {
      controller.clear();
    }
  }

  void _changed() {
    if (!mounted) return;
    if (!widget.controller.isUnlocked && !widget.join) _clearSecrets();
    setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _clearSecrets();
    for (final controller in [
      _origin,
      _vaultId,
      _password,
      _newPassword,
      _confirmation,
      _root,
      _grant,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  bool get _recovery => _mode == 'recoverJoin' || _mode == 'recovery';
  bool get _change =>
      _mode == 'password' || _mode == 'recovery' || _mode == 'recoverJoin';
  Widget _input(
    TextEditingController controller,
    String label, {
    bool secret = false,
    String? Function(String?)? validator,
  }) {
    final field = TextFormField(
      key: ValueKey('sync-$label'),
      controller: controller,
      obscureText: secret,
      enableSuggestions: false,
      autocorrect: false,
      enableIMEPersonalizedLearning: false,
      autofillHints: const [],
      style: secret
          ? const TextStyle(fontFamily: VaultDesign.secretFont)
          : null,
      contextMenuBuilder: (context, state) => SecureEditing.menu(
        context,
        state,
        widget.clipboard,
        allowCopy: !secret,
      ),
      decoration: InputDecoration(labelText: label),
      validator:
          validator ??
          (value) => value == null || value.isEmpty
              ? 'Enter $label.'
              : utf8.encode(value).length > 1024
              ? 'This value is too long.'
              : null,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SecureEditing(
        controller: controller,
        clipboard: widget.clipboard,
        allowCopy: !secret,
        child: field,
      ),
    );
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (!_trusted) {
      setState(
        () =>
            _message = 'Confirm that you trust this server before connecting.',
      );
      return;
    }
    Uri origin;
    try {
      origin = validateSyncOrigin(Uri.parse(_origin.text.trim()));
    } catch (_) {
      setState(
        () => _message =
            'Enter an HTTPS origin, such as https://your-worker.workers.dev.',
      );
      return;
    }
    final password = Uint8List.fromList(utf8.encode(_password.text)),
        next = Uint8List.fromList(utf8.encode(_newPassword.text));
    final root = _root.text,
        grant = _grant.text,
        id = _vaultId.text.trim(),
        mode = _mode;
    _clearSecrets();
    setState(() => _message = null);
    try {
      if (widget.join) {
        await widget.controller.joinSync(
          origin,
          id,
          mode == 'recoverJoin' ? next : password,
          recoveryText: mode == 'recoverJoin' ? root : null,
        );
      } else if (mode == 'password' || mode == 'recovery') {
        await widget.controller.changeSyncPassword(
          password,
          next,
          recoveryText: mode == 'recovery' ? root : null,
        );
      } else {
        await widget.controller.connectSync(
          origin,
          password,
          setupGrant: mode == 'enroll' ? grant : null,
          recoveryText: mode == 'enroll' ? root : null,
        );
      }
    } finally {
      password.fillRange(0, password.length, 0);
      next.fillRange(0, next.length, 0);
    }
    if (mounted && widget.join && widget.controller.isUnlocked) {
      context.go('/sync');
    }
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller,
        colors = VaultColors.of(context),
        busy = c.syncBusy;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.join ? 'Connect an existing vault' : 'Cloud sync'),
        actions: [
          if (c.isUnlocked)
            IconButton(
              onPressed: c.lock,
              tooltip: 'Lock vault',
              icon: const Icon(Icons.lock_outline),
            ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            key: const ValueKey('sync-scroll'),
            padding: const EdgeInsets.all(24),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: colors.rule),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.cloud_sync_outlined),
                    const SizedBox(height: 12),
                    Text(
                      widget.join
                          ? 'Your vault, on another device'
                          : 'Optional sync. Local edits stay available.',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Use your own trusted NULL server on Cloudflare Free. Your master password and recovery key stay on this device. The server receives encrypted records, authentication credentials and traffic metadata.',
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Sign-in lasts until the vault locks. No session token is saved to disk.',
                    ),
                    if (c.isUnlocked) ...[
                      const SizedBox(height: 16),
                      Text(
                        '${c.syncPending} pending changes · ${c.syncConflicts.length} items to review',
                      ),
                      const SizedBox(height: 8),
                      Text(
                        c.syncConnected
                            ? 'Signed in for this unlocked session'
                            : 'Signed out',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      if (c.syncVaultId != null) ...[
                        const SizedBox(height: 12),
                        const Text('Public vault ID for another device'),
                        Text(
                          c.syncVaultId!,
                          style: const TextStyle(
                            fontFamily: VaultDesign.secretFont,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () =>
                              widget.clipboard.copy(c.syncVaultId!),
                          icon: const Icon(Icons.copy, size: 16),
                          label: const Text('Copy vault ID'),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              if (busy) const LinearProgressIndicator(),
              if (_message != null || c.syncMessage != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    _message ?? c.syncMessage!,
                    key: const ValueKey('sync-message'),
                  ),
                ),
              if (c.credentialPending)
                const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: Text(
                    'A credential update is pending. Retry with the same new password and original password or recovery key. If it already succeeded remotely, sign in with the new password.',
                  ),
                ),
              if (c.syncConnected)
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    FilledButton.icon(
                      onPressed: busy ? null : c.syncNow,
                      icon: const Icon(Icons.sync),
                      label: const Text('Sync now'),
                    ),
                    OutlinedButton(
                      onPressed: busy ? null : () => c.manageSyncDevices(),
                      child: const Text('Manage devices'),
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () async {
                              if (await _confirm(
                                'Sign out?',
                                'This clears the session here and attempts to revoke it on the server. Offline copies on other devices remain available.',
                              )) {
                                await c.signOutSync();
                              }
                            },
                      child: const Text('Sign out'),
                    ),
                  ],
                ),
              const SizedBox(height: 24),
              Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _mode,
                      decoration: const InputDecoration(labelText: 'Action'),
                      items: [
                        if (widget.join) ...[
                          const DropdownMenuItem(
                            value: 'join',
                            child: Text('Sign in on this device'),
                          ),
                          const DropdownMenuItem(
                            value: 'recoverJoin',
                            child: Text('Recover with recovery key'),
                          ),
                        ] else ...[
                          const DropdownMenuItem(
                            value: 'signin',
                            child: Text('Sign in'),
                          ),
                          const DropdownMenuItem(
                            value: 'enroll',
                            child: Text('Enroll this local vault'),
                          ),
                          if (c.syncState != null) ...[
                            const DropdownMenuItem(
                              value: 'password',
                              child: Text('Change master password'),
                            ),
                            const DropdownMenuItem(
                              value: 'recovery',
                              child: Text('Reset password with recovery key'),
                            ),
                          ],
                        ],
                      ],
                      onChanged: busy
                          ? null
                          : (value) {
                              _clearSecrets();
                              setState(() => _mode = value!);
                              if (_change && !widget.join) {
                                _origin.text = c.syncState!.origin.toString();
                              }
                            },
                    ),
                    const SizedBox(height: 20),
                    _input(
                      _origin,
                      'Server origin',
                      validator: (value) {
                        try {
                          final endpoint = validateSyncOrigin(
                            Uri.parse(value ?? ''),
                          );
                          if (_change &&
                              !widget.join &&
                              endpoint != c.syncState?.origin) {
                            return 'Credential updates use the configured server.';
                          }
                          return null;
                        } catch (_) {
                          return 'Use an HTTPS origin without a path.';
                        }
                      },
                    ),
                    if (widget.join)
                      _input(
                        _vaultId,
                        'Vault ID',
                        validator: (value) {
                          try {
                            syncIdentifier(value);
                            return null;
                          } catch (_) {
                            return 'Enter the public vault ID from the other device.';
                          }
                        },
                      ),
                    if (!_recovery)
                      _input(
                        _password,
                        _mode == 'password'
                            ? 'Current master password'
                            : 'Master password',
                        secret: true,
                      ),
                    if (_recovery || _mode == 'enroll')
                      _input(_root, 'Recovery key', secret: true),
                    if (_mode == 'enroll')
                      _input(_grant, 'Owner setup grant', secret: true),
                    if (_change) ...[
                      _input(
                        _newPassword,
                        'New master password',
                        secret: true,
                        validator: (value) =>
                            value == null || value.runes.length < 15
                            ? 'Use at least 15 characters.'
                            : utf8.encode(value).length > 1024
                            ? 'Use a shorter password.'
                            : null,
                      ),
                      _input(
                        _confirmation,
                        'Confirm new password',
                        secret: true,
                        validator: (value) => value != _newPassword.text
                            ? 'Passwords do not match.'
                            : null,
                      ),
                      const Padding(
                        padding: EdgeInsets.only(bottom: 16),
                        child: Text(
                          'This revokes all cloud sessions. Offline devices keep their downloaded data and must sign in again. Their pending edits stay local.',
                        ),
                      ),
                    ],
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _trusted,
                      onChanged: busy
                          ? null
                          : (value) =>
                                setState(() => _trusted = value ?? false),
                      title: const Text(
                        'I trust this server and verified its HTTPS address.',
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: busy ? null : _submit,
                      child: Text(
                        busy
                            ? 'Working…'
                            : _change
                            ? 'Update credentials'
                            : _mode == 'enroll'
                            ? 'Enroll and sign in'
                            : 'Sign in',
                      ),
                    ),
                  ],
                ),
              ),
              if (c.syncDevices.isNotEmpty) ...[
                const SizedBox(height: 28),
                Text(
                  'Cloud sessions',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Text('Revoking access cannot erase an offline copy.'),
                for (final device in c.syncDevices)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(device['device_name'] as String),
                    subtitle: Text(
                      device['device_id'] == c.syncState?.deviceId
                          ? 'This device'
                          : 'Expires ${DateTime.fromMillisecondsSinceEpoch((device['expires_at'] as int) * 1000).toLocal().toString().split(' ').first}',
                    ),
                    trailing: TextButton(
                      onPressed: busy
                          ? null
                          : () async {
                              if (await _confirm(
                                'Revoke this session?',
                                'This device will need to sign in before syncing again.',
                              )) {
                                await c.manageSyncDevices(
                                  revoke: device['device_id'] as String,
                                );
                              }
                            },
                      child: const Text('Revoke'),
                    ),
                  ),
              ],
              if (c.syncConflicts.isNotEmpty) ...[
                const SizedBox(height: 28),
                Text(
                  'Review preserved changes',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                for (final conflict in c.syncConflicts)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.items
                                .where((v) => v.id == conflict.id)
                                .first
                                .title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            conflict.kind == 'folderRepair'
                                ? 'The folder relationship changed. This item was moved to the root.'
                                : conflict.localDeleted
                                ? 'A local deletion conflicted with the cloud version. Both the cloud item and a review copy are preserved.'
                                : 'Both versions were preserved as separate encrypted items.',
                          ),
                          Wrap(
                            spacing: 8,
                            children: [
                              TextButton(
                                onPressed: () =>
                                    context.push('/vault?item=${conflict.id}'),
                                child: const Text('Inspect item'),
                              ),
                              for (final choice
                                  in conflict.kind == 'folderRepair'
                                      ? [SyncResolution.keepBoth]
                                      : SyncResolution.values)
                                TextButton(
                                  onPressed: busy
                                      ? null
                                      : () async {
                                          if (choice ==
                                                  SyncResolution.keepBoth ||
                                              await _confirm(
                                                'Resolve this conflict?',
                                                choice ==
                                                        SyncResolution.keepCloud
                                                    ? 'Delete the preserved local copy and keep the cloud item?'
                                                    : conflict.localDeleted
                                                    ? 'Delete the cloud item and the review copy?'
                                                    : 'Delete the cloud version and keep the preserved local item?',
                                              )) {
                                            await c.resolveSync(
                                              conflict.id,
                                              choice,
                                            );
                                          }
                                        },
                                  child: Text(
                                    conflict.kind == 'folderRepair'
                                        ? 'Acknowledge'
                                        : switch (choice) {
                                            SyncResolution.keepBoth =>
                                              'Keep both',
                                            SyncResolution.keepCloud =>
                                              'Keep cloud',
                                            SyncResolution.keepLocal =>
                                              conflict.localDeleted
                                                  ? 'Keep deletion'
                                                  : 'Keep local',
                                          },
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              if (!widget.join && c.syncState != null) ...[
                const SizedBox(height: 24),
                TextButton(
                  onPressed: busy
                      ? null
                      : () async {
                          if (await _confirm(
                            'Reconcile cloud history?',
                            'Use this after a reported server restore or sequence regression. NULL downloads the current cloud snapshot and preserves differing local versions for review. You will need to sign in again.',
                          )) {
                            await c.reconcileSync();
                          }
                        },
                  child: const Text('Reconcile after server restore'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
