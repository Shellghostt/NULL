import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:null_core/null_core.dart';
import 'package:go_router/go_router.dart';

import '../design/vault_theme.dart';
import 'password_generator_dialog.dart';
import 'secure_clipboard.dart';
import 'secure_editing.dart';
import 'vault_controller.dart';
import 'vault_documents.dart';

Uint8List _bytes(String value) => Uint8List.fromList(utf8.encode(value));
VaultCsvPreview _parseCsv((Uint8List, List<VaultItem>) input) =>
    VaultCsv.preview(input.$1, existing: input.$2);

Widget _passwordField({
  required String label,
  required String keyName,
  required TextEditingController controller,
  required SecureClipboard clipboard,
  String? Function(String?)? validator,
}) => SecureEditing(
  controller: controller,
  clipboard: clipboard,
  allowCopy: false,
  child: TextFormField(
    key: ValueKey(keyName),
    controller: controller,
    obscureText: true,
    enableSuggestions: false,
    autocorrect: false,
    enableIMEPersonalizedLearning: false,
    autofillHints: const [],
    contextMenuBuilder: (context, state) =>
        SecureEditing.menu(context, state, clipboard, allowCopy: false),
    decoration: InputDecoration(labelText: label),
    validator: validator,
  ),
);
String? _newPassword(String? value) => value == null || value.runes.length < 15
    ? 'Use at least 15 characters.'
    : utf8.encode(value).length > 1024
    ? 'Use a shorter password.'
    : null;

class DataToolsScreen extends StatefulWidget {
  const DataToolsScreen({
    super.key,
    required this.controller,
    required this.clipboard,
    required this.documents,
  });
  final VaultController controller;
  final SecureClipboard clipboard;
  final VaultDocuments documents;
  @override
  State<DataToolsScreen> createState() => _DataToolsScreenState();
}

class _DataToolsScreenState extends State<DataToolsScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  VaultCsvPreview? _preview;
  bool _working = false;
  String? _message;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    widget.documents.addListener(_changed);
  }

  void _clear() {
    _password.clear();
    _confirmation.clear();
    _preview?.dispose();
    _preview = null;
  }

  void _changed() {
    if (!widget.controller.isUnlocked) _clear();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    widget.documents.removeListener(_changed);
    _clear();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    if (!_form.currentState!.validate() || _working) return;
    final password = _bytes(_password.text);
    _password.clear();
    _confirmation.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      _working = true;
      _message = null;
    });
    Uint8List? archive;
    try {
      archive = await widget.controller.exportBackup(password);
      if (archive != null && mounted && widget.controller.isUnlocked) {
        await widget.documents.saveBackup(archive);
      }
      if (mounted) {
        setState(
          () => _message = widget.documents.message ?? widget.controller.error,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Could not export this backup. Try again.');
      }
    } finally {
      password.fillRange(0, password.length, 0);
      archive?.fillRange(0, archive.length, 0);
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _loadCsv() async {
    final document = widget.documents.pending;
    if (document == null ||
        document.kind != 'csv' ||
        _working ||
        !widget.controller.isUnlocked) {
      return;
    }
    final epoch = widget.controller.viewGeneration;
    setState(() {
      _working = true;
      _message = null;
    });
    Uint8List? bytes;
    VaultCsvPreview? preview;
    try {
      bytes = await widget.documents.read(document);
      if (!mounted ||
          !widget.controller.isUnlocked ||
          widget.controller.viewGeneration != epoch) {
        return;
      }
      final input = bytes;
      final existing = widget.controller.items;
      preview = await compute(_parseCsv, (input, existing));
      if (!mounted ||
          !widget.controller.isUnlocked ||
          widget.controller.viewGeneration != epoch) {
        return;
      }
      _preview?.dispose();
      _preview = preview;
      preview = null;
    } catch (_) {
      if (mounted) _message = 'Could not read this CSV. Check its format and size (8 MiB maximum).';
    } finally {
      preview?.dispose();
      bytes?.fillRange(0, bytes.length, 0);
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _import() async {
    final preview = _preview;
    if (preview == null || preview.selectedRows.isEmpty || _working) return;
    final selectedCount = preview.selectedRows.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Import selected items?'),
        content: Text(
          '$selectedCount items will be added. Existing items will be kept. Your source CSV remains sensitive.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('confirm-csv-import'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !widget.controller.isUnlocked) return;
    setState(() => _working = true);
    final saved = await widget.controller.importCsv(preview);
    if (!mounted) return;
    if (saved) {
      _preview?.dispose();
      _preview = null;
      widget.documents.clear();
      _message = 'Selected items imported and encrypted.';
    } else {
      _message =
          widget.controller.error ?? 'Import did not complete. Try again.';
    }
    setState(() => _working = false);
  }

  Widget _section(BuildContext context, String title, List<Widget> children) {
    final c = VaultColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: c.rule),
          borderRadius: BorderRadius.circular(c.phone ? 22 : 8),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 16),
              ...children,
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final disabled =
        _working || widget.controller.busy || widget.documents.busy;
    return Scaffold(
      appBar: AppBar(title: const Text('Data tools')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            key: const ValueKey('tools-scroll'),
            padding: const EdgeInsets.all(24),
            children: [
              _section(context, 'Encrypted backup', [
                const Text(
                  'Choose an independent backup password. Restore needs this password, not your current master password or local recovery key.',
                ),
                const SizedBox(height: 16),
                Form(
                  key: _form,
                  child: Column(
                    children: [
                      _passwordField(
                        label: 'Backup password',
                        keyName: 'backup-password',
                        controller: _password,
                        clipboard: widget.clipboard,
                        validator: _newPassword,
                      ),
                      const SizedBox(height: 16),
                      _passwordField(
                        label: 'Confirm backup password',
                        keyName: 'confirm-backup-password',
                        controller: _confirmation,
                        clipboard: widget.clipboard,
                        validator: (value) => value != _password.text
                            ? 'Passwords do not match.'
                            : null,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const ValueKey('export-backup'),
                  onPressed: disabled ? null : _export,
                  icon: const Icon(Icons.save_alt),
                  label: const Text('Export encrypted backup'),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Restore is available from setup in an empty app. Android file picking locks NULL; the exported file is already encrypted.',
                  style: TextStyle(fontSize: 13),
                ),
              ]),
              _section(context, 'Import CSV', [
                const Text(
                  'Chrome and Bitwarden CSV only. Preview before adding items. Passwords remain hidden. Source CSV files are plaintext and remain sensitive.',
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  key: const ValueKey('choose-csv'),
                  onPressed: disabled
                      ? null
                      : () => widget.documents.choose('csv'),
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Choose CSV'),
                ),
                if (widget.documents.pending?.kind == 'csv') ...[
                  const SizedBox(height: 12),
                  FilledButton(
                    key: const ValueKey('load-csv'),
                    onPressed: disabled ? null : _loadCsv,
                    child: const Text('Load selected CSV'),
                  ),
                ],
                if (_preview case final preview?) ...[
                  const SizedBox(height: 20),
                  Text(
                    '${preview.format} · ${preview.rows.length} readable · ${preview.duplicateCount} exact duplicates · ${preview.rejectedCount} skipped',
                  ),
                  if (preview.rejectedCount > 0)
                    const Text(
                      'Skipped rows contain unsupported data or invalid settings. Custom fields, reprompt policies and unsupported item types are not silently dropped.',
                    ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 260,
                    child: ListView.builder(
                      itemCount: preview.rows.length,
                      itemBuilder: (context, index) {
                        final row = preview.rows[index];
                        return CheckboxListTile(
                          value: row.selected,
                          onChanged: disabled
                              ? null
                              : (value) => setState(
                                  () => row.selected = value ?? false,
                                ),
                          title: Text(
                            row.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${row.type}${row.folder.isEmpty ? '' : ' · ${row.folder}'}${row.duplicate ? ' · Exact duplicate' : ''} · Secrets hidden',
                          ),
                        );
                      },
                    ),
                  ),
                  FilledButton(
                    key: const ValueKey('import-csv'),
                    onPressed: disabled || preview.selectedRows.isEmpty
                        ? null
                        : _import,
                    child: Text(
                      'Import ${preview.selectedRows.length} selected items',
                    ),
                  ),
                ],
              ]),
              _section(context, 'Password generator', [
                const Text(
                  'Generate locally with secure random choices. Nothing is saved automatically.',
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: disabled
                      ? null
                      : () => showDialog<String>(
                          context: context,
                          builder: (_) => PasswordGeneratorDialog(
                            controller: widget.controller,
                            clipboard: widget.clipboard,
                            allowUse: false,
                          ),
                        ),
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('Open generator'),
                ),
              ]),
              if (_message ?? widget.documents.message case final message?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(message),
                ),
              if (disabled) const LinearProgressIndicator(),
              const Text(
                'Development preview · Use synthetic data only.',
                style: TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RestoreBackupScreen extends StatefulWidget {
  const RestoreBackupScreen({
    super.key,
    required this.controller,
    required this.clipboard,
    required this.documents,
  });
  final VaultController controller;
  final SecureClipboard clipboard;
  final VaultDocuments documents;
  @override
  State<RestoreBackupScreen> createState() => _RestoreBackupScreenState();
}

class _RestoreBackupScreenState extends State<RestoreBackupScreen> {
  final _form = GlobalKey<FormState>();
  final _backupPassword = TextEditingController(),
      _master = TextEditingController(),
      _confirmation = TextEditingController();
  Uint8List? _archive;
  String? _message;
  bool _loading = false;
  int _epoch = 0;
  @override
  void initState() {
    super.initState();
    _epoch = widget.controller.viewGeneration;
    widget.controller.addListener(_changed);
    widget.documents.addListener(_changed);
  }

  void _changed() {
    if (_epoch != widget.controller.viewGeneration) {
      _epoch = widget.controller.viewGeneration;
      _backupPassword.clear();
      _master.clear();
      _confirmation.clear();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    widget.documents.removeListener(_changed);
    for (final field in [_backupPassword, _master, _confirmation]) {
      field.clear();
      field.dispose();
    }
    _archive?.fillRange(0, _archive!.length, 0);
    _archive = null;
    super.dispose();
  }

  Future<void> _load() async {
    final document = widget.documents.pending;
    if (document == null ||
        document.kind != 'backup' ||
        _loading ||
        widget.controller.stage != VaultStage.setup) {
      return;
    }
    final epoch = widget.controller.viewGeneration;
    setState(() {
      _loading = true;
      _message = null;
    });
    Uint8List? archive;
    try {
      archive = await widget.documents.read(document);
      if (!mounted ||
          epoch != widget.controller.viewGeneration ||
          widget.controller.stage != VaultStage.setup) {
        return;
      }
      _archive?.fillRange(0, _archive!.length, 0);
      _archive = archive;
      archive = null;
    } catch (_) {
      if (mounted) _message = 'Could not load this backup (64 MiB maximum).';
    } finally {
      archive?.fillRange(0, archive.length, 0);
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _restore() async {
    if (!_form.currentState!.validate() ||
        _archive == null ||
        widget.controller.busy) {
      return;
    }
    final backupPassword = _bytes(_backupPassword.text),
        newPassword = _bytes(_master.text);
    _backupPassword.clear();
    _master.clear();
    _confirmation.clear();
    FocusScope.of(context).unfocus();
    final prepared = await widget.controller.prepareRestore(
      _archive!,
      backupPassword,
      newPassword,
    );
    if (!mounted) return;
    if (prepared) {
      context.go('/setup');
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Restore backup')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          key: const ValueKey('restore-scroll'),
          padding: const EdgeInsets.all(24),
          children: [
            const Text(
              'Restore into a fresh app only. Existing vaults are never replaced. The archive is fully authenticated before anything is saved.',
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              key: const ValueKey('choose-backup'),
              onPressed: widget.documents.busy || widget.controller.busy
                  ? null
                  : () => widget.documents.choose('backup'),
              icon: const Icon(Icons.folder_open_outlined),
              label: const Text('Choose encrypted backup'),
            ),
            if (widget.documents.pending?.kind == 'backup') ...[
              const SizedBox(height: 12),
              OutlinedButton(
                key: const ValueKey('load-backup'),
                onPressed: _loading || widget.controller.busy ? null : _load,
                child: const Text('Load selected backup'),
              ),
            ],
            if (_archive != null) ...[
              const SizedBox(height: 20),
              const Text(
                'Encrypted backup loaded. Enter its independent backup password.',
              ),
              const SizedBox(height: 16),
              Form(
                key: _form,
                child: Column(
                  children: [
                    _passwordField(
                      label: 'Backup password',
                      keyName: 'restore-backup-password',
                      controller: _backupPassword,
                      clipboard: widget.clipboard,
                      validator: (value) =>
                          value == null ||
                              value.isEmpty ||
                              utf8.encode(value).length > 1024
                          ? 'Enter the backup password.'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    _passwordField(
                      label: 'New local master password',
                      keyName: 'restore-master-password',
                      controller: _master,
                      clipboard: widget.clipboard,
                      validator: _newPassword,
                    ),
                    const SizedBox(height: 16),
                    _passwordField(
                      label: 'Confirm new master password',
                      keyName: 'restore-confirm-password',
                      controller: _confirmation,
                      clipboard: widget.clipboard,
                      validator: (value) => value != _master.text
                          ? 'Passwords do not match.'
                          : null,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                key: const ValueKey('authenticate-backup'),
                onPressed: widget.controller.busy ? null : _restore,
                child: Text(
                  widget.controller.busy
                      ? 'Authenticating…'
                      : 'Authenticate and continue',
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Next, save and acknowledge your new local recovery key. Your backup password stays unchanged.',
              ),
            ],
            if (_message ?? widget.controller.error case final message?)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(message),
              ),
            if (_loading) const LinearProgressIndicator(),
          ],
        ),
      ),
    ),
  );
}
