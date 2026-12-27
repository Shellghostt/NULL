import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:null_core/null_core.dart';

import '../design/vault_theme.dart';
import 'vault_controller.dart';
import 'secure_clipboard.dart';
import 'secure_editing.dart';
import 'password_generator_dialog.dart';

const itemTypeLabels = {
  'login': 'Login',
  'note': 'Secure note',
  'apiKey': 'API key',
  'sshKey': 'SSH key',
  'folder': 'Folder',
};
const itemFieldLabels = {
  'username': 'Username',
  'password': 'Password',
  'website': 'Website',
  'note': 'Notes',
  'apiKey': 'API key',
  'privateKey': 'Private key',
  'publicKey': 'Public key',
  'passphrase': 'Passphrase',
  'totp': 'TOTP secret or otpauth URI',
};
const secretFields = {'password', 'apiKey', 'privateKey', 'passphrase', 'totp'};
List<String> fieldsForType(String type) => switch (type) {
  'login' => ['username', 'password', 'website', 'totp', 'note'],
  'note' => ['note'],
  'apiKey' => ['apiKey', 'website', 'note'],
  'sshKey' => ['privateKey', 'publicKey', 'passphrase', 'note'],
  _ => [],
};

class ItemEditor extends StatefulWidget {
  const ItemEditor({
    super.key,
    required this.controller,
    required this.id,
    required this.clipboard,
    this.initialType = 'login',
  });
  final VaultController controller;
  final String id;
  final SecureClipboard clipboard;
  final String initialType;
  @override
  State<ItemEditor> createState() => _ItemEditorState();
}

class _ItemEditorState extends State<ItemEditor> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _tags = TextEditingController();
  final Map<String, TextEditingController> _fields = {};
  final Set<String> _revealed = {};
  late String _type;
  late String _id;
  String _folder = '';
  bool _favourite = false;
  bool _dirty = false;
  bool _leaving = false;
  bool _missing = false;
  @override
  void initState() {
    super.initState();
    VaultItem? old;
    for (final item in widget.controller.items) {
      if (item.id == widget.id) old = item;
    }
    _missing = widget.id != 'new' && old == null;
    _type =
        old?.type ??
        (itemTypeLabels.containsKey(widget.initialType)
            ? widget.initialType
            : 'login');
    _id = old?.id ?? widget.controller.newItemId();
    _title.text = old?.title ?? '';
    _tags.text = old?.tags.join(', ') ?? '';
    _folder = old?.folderId ?? '';
    _favourite = old?.favourite ?? false;
    for (final field in itemFieldLabels.keys) {
      _fields[field] = TextEditingController(text: old?.fields[field] ?? '');
    }
    widget.controller.addListener(_controllerChanged);
  }

  void _controllerChanged() {
    if (!widget.controller.isUnlocked) {
      _title.clear();
      _tags.clear();
      for (final field in _fields.values) {
        field.clear();
      }
      _revealed.clear();
      _dirty = false;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_controllerChanged);
    _title.clear();
    _tags.clear();
    _title.dispose();
    _tags.dispose();
    for (final field in _fields.values) {
      field.clear();
      field.dispose();
    }
    super.dispose();
  }

  void _changed() {
    if (!_dirty) setState(() => _dirty = true);
    widget.controller.touch();
  }

  Future<void> _generatePassword() async {
    final epoch = widget.controller.viewGeneration;
    final value = await showDialog<String>(
      context: context,
      builder: (_) => PasswordGeneratorDialog(
        controller: widget.controller,
        clipboard: widget.clipboard,
      ),
    );
    if (value != null &&
        mounted &&
        widget.controller.isUnlocked &&
        epoch == widget.controller.viewGeneration) {
      _fields['password']!.text = value;
      _changed();
    }
  }

  Future<void> _cancel() async {
    if (_dirty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Discard changes?'),
          content: const Text('Your unsaved changes will be lost.'),
          actions: [
            TextButton(
              onPressed: () => context.pop(false),
              child: const Text('Keep editing'),
            ),
            FilledButton(
              onPressed: () => context.pop(true),
              child: const Text('Discard'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    setState(() => _leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/vault');
        }
      }
    });
  }

  Future<void> _save() async {
    if (widget.controller.busy || !_form.currentState!.validate()) return;
    final tags = _tags.text
        .split(',')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList();
    VaultItem item;
    try {
      final existing = widget.controller.items
          .where((value) => value.id == _id)
          .firstOrNull;
      item = VaultItem(
        id: _id,
        type: _type,
        title: _title.text.trim(),
        fields: {
          for (final name in fieldsForType(_type))
            if (_fields[name]!.text.isNotEmpty) name: _fields[name]!.text,
        },
        folderId: _folder.isEmpty ? null : _folder,
        tags: tags,
        favourite: _type != 'folder' && _favourite,
        review: existing?.review,
        autofill: existing?.autofill,
      );
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Check the item fields and tags.')),
      );
      return;
    }
    final saved = await widget.controller.save(item);
    if (!mounted || !widget.controller.isUnlocked) return;
    if (saved) {
      setState(() => _leaving = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.go(
            Uri(path: '/vault', queryParameters: {'item': _id}).toString(),
          );
        }
      });
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_missing) {
      return Scaffold(
        appBar: AppBar(title: const Text('Item unavailable')),
        body: Center(
          child: TextButton(
            onPressed: () => context.go('/vault'),
            child: const Text('Return to vault'),
          ),
        ),
      );
    }
    final c = VaultColors.of(context);
    final folders = widget.controller.items
        .where((item) => item.type == 'folder' && item.id != _id)
        .toList();
    return PopScope(
      canPop: !_dirty || _leaving,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _cancel();
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: c.background,
          leading: IconButton(
            onPressed: _cancel,
            tooltip: 'Cancel editing',
            icon: const Icon(Icons.arrow_back),
          ),
          title: Text(widget.id == 'new' ? 'New item' : 'Edit item'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: FilledButton(
                key: const ValueKey('save-item'),
                onPressed: widget.controller.busy ? null : _save,
                child: Text(widget.controller.busy ? 'Saving…' : 'Save'),
              ),
            ),
          ],
        ),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Form(
              key: _form,
              child: ListView(
                key: const ValueKey('item-editor-scroll'),
                padding: const EdgeInsets.all(24),
                children: [
                  SecureEditing(
                    controller: _title,
                    clipboard: widget.clipboard,
                    onCut: _changed,
                    child: TextFormField(
                      key: const ValueKey('item-title'),
                      controller: _title,
                      contextMenuBuilder: (context, state) =>
                          SecureEditing.menu(
                            context,
                            state,
                            widget.clipboard,
                            onCut: _changed,
                          ),
                      decoration: const InputDecoration(labelText: 'Title'),
                      textCapitalization: TextCapitalization.sentences,
                      enableIMEPersonalizedLearning: false,
                      enableSuggestions: false,
                      autocorrect: false,
                      onChanged: (_) => _changed(),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Enter a title.'
                          : value.length > 256
                          ? 'Keep the title under 256 characters.'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 20),
                  DropdownButtonFormField<String>(
                    initialValue: _type,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: itemTypeLabels.entries
                        .map(
                          (entry) => DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value),
                          ),
                        )
                        .toList(),
                    onChanged: widget.id != 'new'
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() {
                                _type = value;
                                _changed();
                              });
                            }
                          },
                  ),
                  for (final name in fieldsForType(_type)) ...[
                    const SizedBox(height: 20),
                    SecureEditing(
                      controller: _fields[name]!,
                      clipboard: widget.clipboard,
                      onCut: _changed,
                      child: TextFormField(
                        key: ValueKey('field-$name'),
                        controller: _fields[name],
                        contextMenuBuilder: (context, state) =>
                            SecureEditing.menu(
                              context,
                              state,
                              widget.clipboard,
                              onCut: _changed,
                            ),
                        obscureText:
                            secretFields.contains(name) &&
                            !_revealed.contains(name),
                        maxLines:
                            secretFields.contains(name) &&
                                !_revealed.contains(name)
                            ? 1
                            : (name == 'note' ||
                                      name == 'publicKey' ||
                                      name == 'privateKey'
                                  ? 6
                                  : 1),
                        enableSuggestions: false,
                        autocorrect: false,
                        enableIMEPersonalizedLearning: false,
                        autofillHints: const [],
                        style:
                            secretFields.contains(name) || name == 'publicKey'
                            ? secretStyle(context)
                            : null,
                        decoration: InputDecoration(
                          labelText: itemFieldLabels[name],
                          alignLabelWithHint: true,
                          suffixIcon: secretFields.contains(name)
                              ? IconButton(
                                  tooltip: _revealed.contains(name)
                                      ? 'Hide ${itemFieldLabels[name]}'
                                      : 'Show ${itemFieldLabels[name]}',
                                  onPressed: () => setState(() {
                                    if (!_revealed.add(name)) {
                                      _revealed.remove(name);
                                    }
                                    widget.controller.touch();
                                  }),
                                  icon: Icon(
                                    _revealed.contains(name)
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                  ),
                                )
                              : null,
                        ),
                        onChanged: (_) => _changed(),
                        validator: (value) {
                          if ((value?.length ?? 0) > 65536) {
                            return 'Keep this field under 65,536 characters.';
                          }
                          if (name == 'totp' && (value ?? '').isNotEmpty) {
                            try {
                              TotpConfig.parse(value!);
                            } catch (_) {
                              return 'Enter a supported Base32 seed or TOTP URI.';
                            }
                          }
                          return null;
                        },
                      ),
                    ),
                    if (name == 'password')
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          key: const ValueKey('generate-password'),
                          onPressed: widget.controller.busy
                              ? null
                              : _generatePassword,
                          icon: const Icon(Icons.auto_awesome_outlined),
                          label: const Text('Generate password'),
                        ),
                      ),
                  ],
                  const SizedBox(height: 20),
                  DropdownButtonFormField<String>(
                    initialValue: folders.any((item) => item.id == _folder)
                        ? _folder
                        : '',
                    decoration: const InputDecoration(labelText: 'Folder'),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('No folder'),
                      ),
                      ...folders.map(
                        (item) => DropdownMenuItem(
                          value: item.id,
                          child: Text(
                            item.title,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (value) => setState(() {
                      _folder = value ?? '';
                      _changed();
                    }),
                  ),
                  const SizedBox(height: 20),
                  SecureEditing(
                    controller: _tags,
                    clipboard: widget.clipboard,
                    onCut: _changed,
                    child: TextFormField(
                      key: const ValueKey('item-tags'),
                      controller: _tags,
                      contextMenuBuilder: (context, state) =>
                          SecureEditing.menu(
                            context,
                            state,
                            widget.clipboard,
                            onCut: _changed,
                          ),
                      enableIMEPersonalizedLearning: false,
                      enableSuggestions: false,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Tags',
                        hintText: 'Personal, work',
                      ),
                      onChanged: (_) => _changed(),
                      validator: (value) {
                        final tags = (value ?? '')
                            .split(',')
                            .map((v) => v.trim())
                            .where((v) => v.isNotEmpty);
                        return tags.length > 32 ||
                                tags.any((v) => v.length > 64)
                            ? 'Use up to 32 tags, each under 65 characters.'
                            : null;
                      },
                    ),
                  ),
                  if (_type != 'folder')
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _favourite,
                      onChanged: (value) => setState(() {
                        _favourite = value ?? false;
                        _changed();
                      }),
                      title: const Text('Favourite'),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                  if (widget.controller.error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        widget.controller.error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  Text(
                    'Changes are encrypted before they reach local storage.',
                    style: TextStyle(color: c.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
