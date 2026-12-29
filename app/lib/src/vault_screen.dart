import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:null_core/null_core.dart';

import '../design/vault_theme.dart';
import '../design/null_brand.dart';
import 'item_editor.dart';
import 'secure_clipboard.dart';
import 'vault_controller.dart';
import 'totp_code.dart';

class VaultScreen extends StatefulWidget {
  const VaultScreen({
    super.key,
    required this.controller,
    required this.clipboard,
    required this.onTheme,
    this.initialItemId,
  });
  final VaultController controller;
  final SecureClipboard clipboard;
  final VoidCallback onTheme;
  final String? initialItemId;
  @override
  State<VaultScreen> createState() => VaultScreenState();
}

class VaultScreenState extends State<VaultScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  String _view = 'home';
  String _filter = 'all';
  String? _selected;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_controllerChanged);
    _acceptSelection(widget.initialItemId);
  }

  void _acceptSelection(String? id) {
    if (id == null || !widget.controller.isUnlocked) return;
    for (final item in widget.controller.items) {
      if (item.id != id) continue;
      _selected = id;
      _view = 'detail';
      _search.clear();
      _filter = item.type == 'folder'
          ? (item.folderId == null ? 'folders' : 'folder:${item.folderId}')
          : 'all';
      break;
    }
  }

  @override
  void didUpdateWidget(covariant VaultScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialItemId != widget.initialItemId) {
      _acceptSelection(widget.initialItemId);
    }
  }

  void _controllerChanged() {
    if (!widget.controller.isUnlocked) {
      _search.clear();
      _selected = null;
      _filter = 'all';
      _view = 'home';
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_controllerChanged);
    _search.clear();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void focusSearch() {
    if (!widget.controller.isUnlocked) return;
    setState(() {
      _view = 'list';
      _filter = 'all';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  Future<void> newItem({String type = 'login'}) async {
    if (!widget.controller.isUnlocked) return;
    final id = await context.push<String>('/edit/new?type=$type');
    if (mounted && widget.controller.isUnlocked && id != null) {
      setState(() {
        _selected = id;
        _filter = 'all';
        _search.clear();
        _view = 'detail';
      });
    }
  }

  Future<void> _edit(VaultItem item) async {
    final id = await context.push<String>('/edit/${item.id}');
    if (mounted && widget.controller.isUnlocked && id != null) {
      setState(() => _selected = id);
    }
  }

  void _setFilter(String value) {
    widget.controller.touch();
    setState(() {
      _filter = value;
      _selected = null;
      _view = 'list';
      _search.clear();
    });
  }

  void _choose(VaultItem item) {
    widget.controller.touch();
    if (item.type == 'folder') {
      _setFilter('folder:${item.id}');
    } else {
      setState(() {
        _selected = item.id;
        _view = 'detail';
      });
    }
  }

  List<VaultItem> _visible(List<VaultItem> items) {
    final searched = _search.text.trim().isEmpty
        ? items
        : widget.controller.search(_search.text);
    return searched
        .where(
          (item) => switch (_filter) {
            'all' => item.type != 'folder',
            'favourites' => item.type != 'folder' && item.favourite,
            'folders' => item.type == 'folder' && item.folderId == null,
            'keys' => item.type == 'apiKey' || item.type == 'sshKey',
            _ when _filter.startsWith('folder:') =>
              item.folderId == _filter.substring(7),
            _ => item.type == _filter,
          },
        )
        .toList(growable: false);
  }

  String _label(List<VaultItem> items) {
    if (_filter.startsWith('folder:')) {
      for (final item in items) {
        if (item.id == _filter.substring(7)) return item.title;
      }
      return 'Folder';
    }
    return switch (_filter) {
      'all' => 'All items',
      'favourites' => 'Favourites',
      'folders' => 'Folders',
      'keys' => 'Keys',
      _ => itemTypeLabels[_filter] ?? 'Items',
    };
  }

  Widget _searchField() => TextField(
    key: const ValueKey('vault-search'),
    controller: _search,
    focusNode: _searchFocus,
    decoration: InputDecoration(
      hintText: 'Search your vault',
      prefixIcon: const Icon(Icons.search),
      suffixIcon: _search.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Clear search',
              onPressed: () => setState(_search.clear),
              icon: const Icon(Icons.close),
            ),
    ),
    onChanged: (_) {
      widget.controller.touch();
      setState(() {});
    },
    autocorrect: false,
    enableIMEPersonalizedLearning: false,
  );

  Widget _itemList(List<VaultItem> items, {required bool phone}) {
    final c = VaultColors.of(context);
    final shown = _visible(items);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _label(items),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Text(
                '${shown.length} ${_filter == 'folders' ? 'folders' : 'items'}',
                style: TextStyle(color: c.muted, fontSize: 13),
              ),
            ],
          ),
        ),
        if (phone)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: _searchField(),
          ),
        if (_filter.startsWith('folder:'))
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _setFilter('folders'),
                icon: const Icon(Icons.arrow_back, size: 16),
                label: const Text('Folders'),
              ),
            ),
          ),
        Expanded(
          child: shown.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          _filter == 'folders'
                              ? Icons.folder_outlined
                              : Icons.key_outlined,
                          size: 32,
                          color: c.muted,
                        ),
                        const SizedBox(height: 20),
                        Text(
                          _search.text.isNotEmpty
                              ? 'No matching items'
                              : _filter == 'folders'
                              ? 'No folders yet'
                              : 'Your vault starts here',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _search.text.isNotEmpty
                              ? 'Try a name, username, website, or tag.'
                              : 'Add an item to keep it available offline.',
                          style: TextStyle(color: c.muted),
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: () => newItem(
                            type: _filter == 'folders' ? 'folder' : 'login',
                          ),
                          icon: const Icon(Icons.add),
                          label: Text(
                            _filter == 'folders' ? 'New folder' : 'New item',
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  key: const ValueKey('vault-item-list'),
                  padding: EdgeInsets.symmetric(horizontal: phone ? 16 : 0),
                  itemCount: shown.length,
                  itemBuilder: (context, index) {
                    final item = shown[index];
                    final selected =
                        item.id ==
                        (_selected ?? (phone ? null : shown.first.id));
                    return Padding(
                      padding: EdgeInsets.only(bottom: phone ? 8 : 0),
                      child: Material(
                        color: selected
                            ? c.selection
                            : phone
                            ? c.surface
                            : c.background,
                        borderRadius: phone
                            ? BorderRadius.circular(20)
                            : BorderRadius.zero,
                        child: ListTile(
                          key: ValueKey('item-${item.id}'),
                          selected: selected,
                          dense: !phone,
                          minTileHeight: phone ? 72 : 64,
                          selectedColor: c.ink,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: phone ? 16 : 24,
                            vertical: phone ? 10 : 4,
                          ),
                          leading: Container(
                            width: 36,
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: c.surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: c.rule),
                            ),
                            child: item.type == 'folder'
                                ? const Icon(Icons.folder_outlined, size: 18)
                                : Text(
                                    item.title.characters.first.toUpperCase(),
                                    style: TextStyle(
                                      color: c.ink,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                          ),
                          title: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          subtitle: Text(
                            item.fields['username']?.isNotEmpty == true
                                ? item.fields['username']!
                                : itemTypeLabels[item.type] ?? 'Item',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, color: c.muted),
                          ),
                          trailing: item.favourite
                              ? Icon(
                                  Icons.star_border_rounded,
                                  size: 18,
                                  color: phone ? c.ink : c.accent,
                                )
                              : item.type == 'folder'
                              ? IconButton(
                                  key: ValueKey('folder-options-${item.id}'),
                                  tooltip: 'Folder details',
                                  icon: const Icon(Icons.more_horiz),
                                  onPressed: () => setState(() {
                                    _selected = item.id;
                                    _view = 'detail';
                                  }),
                                )
                              : null,
                          onTap: () => _choose(item),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _tile({
    required String title,
    required int count,
    required IconData icon,
    required VoidCallback action,
    Color? fill,
    bool large = false,
  }) {
    final c = VaultColors.of(context);
    final darkInk = fill != null;
    final ink = darkInk ? VaultDesign.tileInk : c.ink;
    return Material(
      color: fill ?? c.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: fill ?? c.rule),
      ),
      child: InkWell(
        onTap: action,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: DefaultTextStyle(
            style: TextStyle(
              fontFamily: VaultDesign.bodyFont,
              color: ink,
              fontSize: 16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: VaultDesign.tileIcon,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, color: VaultDesign.tileInk, size: 19),
                    ),
                    const Spacer(),
                    if (!large)
                      Text(
                        '$count',
                        style: const TextStyle(fontSize: 20, fontFeatures: []),
                      ),
                  ],
                ),
                const Spacer(),
                if (large)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '$count',
                      style: const TextStyle(
                        fontSize: 52,
                        height: 1.1,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(Icons.north_east, size: 16, color: ink),
                  ],
                ),
                if (large) ...[
                  const SizedBox(height: 4),
                  Text(
                    'All your saved items',
                    style: TextStyle(color: ink, fontSize: 12, height: 1.5),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _home(List<VaultItem> items) {
    final c = VaultColors.of(context);
    final entries = items.where((item) => item.type != 'folder').toList();
    final favourites = entries.where((item) => item.favourite).toList();
    final scale = (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(
      1.0,
      2.0,
    );
    final tall = 220 * scale;
    final short = (tall - 8) / 2;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Personal vault',
                    style: TextStyle(color: c.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Your vault',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 70,
              child: Text(
                'Available offline',
                style: TextStyle(color: c.muted, fontSize: 12),
                textAlign: TextAlign.right,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: focusSearch,
          icon: const Icon(Icons.search, size: 18),
          label: const Align(
            alignment: Alignment.centerLeft,
            child: Text('Search your vault'),
          ),
        ),
        const SizedBox(height: 16),
        if (scale > 1.3)
          for (final tile in [
            (
              title: 'Vault',
              count: entries.length,
              icon: Icons.lock_outline,
              fill: VaultDesign.blue,
              filter: 'all',
            ),
            (
              title: 'Favourites',
              count: favourites.length,
              icon: Icons.star_border_rounded,
              fill: null,
              filter: 'favourites',
            ),
            (
              title: 'Secure notes',
              count: entries.where((item) => item.type == 'note').length,
              icon: Icons.note_outlined,
              fill: VaultDesign.lilac,
              filter: 'note',
            ),
            (
              title: 'Folders',
              count: items.where((item) => item.type == 'folder').length,
              icon: Icons.folder_outlined,
              fill: VaultDesign.sage,
              filter: 'folders',
            ),
            (
              title: 'Keys',
              count: entries
                  .where(
                    (item) => item.type == 'apiKey' || item.type == 'sshKey',
                  )
                  .length,
              icon: Icons.key_outlined,
              fill: VaultDesign.slate,
              filter: 'keys',
            ),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SizedBox(
                height: 140 * scale,
                child: _tile(
                  title: tile.title,
                  count: tile.count,
                  icon: tile.icon,
                  fill: tile.fill,
                  action: () => _setFilter(tile.filter),
                ),
              ),
            )
        else ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SizedBox(
                  height: tall,
                  child: _tile(
                    title: 'Vault',
                    count: entries.length,
                    icon: Icons.lock_outline,
                    fill: VaultDesign.blue,
                    large: true,
                    action: () => _setFilter('all'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  children: [
                    SizedBox(
                      height: short,
                      child: _tile(
                        title: 'Favourites',
                        count: favourites.length,
                        icon: Icons.star_border_rounded,
                        action: () => _setFilter('favourites'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: short,
                      child: _tile(
                        title: 'Secure notes',
                        count: entries
                            .where((item) => item.type == 'note')
                            .length,
                        icon: Icons.note_outlined,
                        fill: VaultDesign.lilac,
                        action: () => _setFilter('note'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 112 * scale,
                  child: _tile(
                    title: 'Folders',
                    count: items.where((item) => item.type == 'folder').length,
                    icon: Icons.folder_outlined,
                    fill: VaultDesign.sage,
                    action: () => _setFilter('folders'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 112 * scale,
                  child: _tile(
                    title: 'Keys',
                    count: entries
                        .where(
                          (item) =>
                              item.type == 'apiKey' || item.type == 'sshKey',
                        )
                        .length,
                    icon: Icons.key_outlined,
                    fill: VaultDesign.slate,
                    action: () => _setFilter('keys'),
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Pinned items',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
              ),
            ),
            TextButton(
              onPressed: () => _setFilter('favourites'),
              child: Text(
                'See all',
                style: TextStyle(color: c.muted, fontSize: 12),
              ),
            ),
          ],
        ),
        if (favourites.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Favourite an item to keep it close.',
              style: TextStyle(color: c.muted, fontSize: 13),
            ),
          ),
        for (final item in favourites.take(3))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              radius: 17,
              backgroundColor: c.surface,
              foregroundColor: c.ink,
              child: Text(
                item.title.characters.first.toUpperCase(),
                style: const TextStyle(fontSize: 14),
              ),
            ),
            title: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            subtitle: Text(
              item.fields['username'] ?? itemTypeLabels[item.type]!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: c.muted),
            ),
            trailing: Icon(Icons.north_east, size: 16, color: c.muted),
            onTap: () => _choose(item),
          ),
        if (entries.isEmpty) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('first-item'),
            onPressed: () => newItem(),
            icon: const Icon(Icons.add),
            label: const Text('Add your first item'),
          ),
        ],
      ],
    );
  }

  Widget _sidebar(List<VaultItem> items, double width) {
    final c = VaultColors.of(context);
    Widget link(
      String label,
      IconData icon,
      String filter, {
      String? trailing,
      double indent = 0,
    }) => Padding(
      padding: EdgeInsets.only(left: indent),
      child: ListTile(
        dense: true,
        minTileHeight: 44,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        selected: _filter == filter && _view != 'settings',
        selectedTileColor: c.selection,
        selectedColor: c.accent,
        leading: Icon(icon, size: 18),
        title: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14),
        ),
        trailing: trailing == null
            ? null
            : Text(trailing, style: TextStyle(color: c.muted, fontSize: 13)),
        onTap: () => _setFilter(filter),
      ),
    );
    final folderLinks = <Widget>[];
    final stack = <({VaultItem item, int level})>[];
    final folders = items.where((item) => item.type == 'folder').toList();
    for (final folder
        in folders.where((item) => item.folderId == null).toList().reversed) {
      stack.add((item: folder, level: 0));
    }
    while (stack.isNotEmpty) {
      final entry = stack.removeLast();
      folderLinks.add(
        link(
          entry.item.title,
          Icons.folder_outlined,
          'folder:${entry.item.id}',
          indent: (entry.level * 12.0).clamp(0, 48),
        ),
      );
      for (final child
          in folders
              .where((item) => item.folderId == entry.item.id)
              .toList()
              .reversed) {
        stack.add((item: child, level: entry.level + 1));
      }
    }
    return Container(
      width: width,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: c.rule)),
      ),
      child: Material(
        color: c.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 24, 20, 4),
              child: Row(
                children: [
                  NullBrandIcon(size: 26),
                  SizedBox(width: 12),
                  Text(
                    'NULL',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Text(
                'Personal vault',
                style: TextStyle(color: c.muted, fontSize: 13),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  link(
                    'All items',
                    Icons.grid_view_outlined,
                    'all',
                    trailing:
                        '${items.where((item) => item.type != 'folder').length}',
                  ),
                  link(
                    'Favourites',
                    Icons.star_border_rounded,
                    'favourites',
                    trailing:
                        '${items.where((item) => item.type != 'folder' && item.favourite).length}',
                  ),
                  link('Logins', Icons.key_outlined, 'login'),
                  link('Secure notes', Icons.note_outlined, 'note'),
                  link('API keys', Icons.key_outlined, 'apiKey'),
                  link('SSH keys', Icons.terminal, 'sshKey'),
                  const SizedBox(height: 28),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Folders',
                            style: TextStyle(fontSize: 12, color: c.muted),
                          ),
                        ),
                        IconButton(
                          tooltip: 'New folder',
                          onPressed: () => newItem(type: 'folder'),
                          icon: const Icon(
                            Icons.create_new_folder_outlined,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ...folderLinks,
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  ListTile(
                    dense: true,
                    leading: Icon(Icons.check, size: 16, color: c.muted),
                    title: Text(
                      'Available offline',
                      style: TextStyle(fontSize: 12, color: c.muted),
                    ),
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.tune, size: 18),
                    title: const Text(
                      'Settings',
                      style: TextStyle(fontSize: 14),
                    ),
                    onTap: () => setState(() => _view = 'settings'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _settings() {
    final c = VaultColors.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Settings', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 24),
        if (widget.controller.androidIntegrationSupported)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.fingerprint),
            title: const Text('Android unlock and autofill'),
            subtitle: const Text(
              'Biometrics, signed app permissions and autofill',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/android'),
          ),
        ListTile(
          key: const ValueKey('open-data-tools'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.import_export),
          title: const Text('Backup and data tools'),
          subtitle: const Text(
            'Encrypted backup, CSV import, password generator',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/tools'),
        ),
        const Divider(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.brightness_6_outlined),
          title: const Text('Colour theme'),
          subtitle: const Text('Switch between light and dark'),
          trailing: OutlinedButton(
            onPressed: widget.onTheme,
            child: const Text('Change'),
          ),
        ),
        const Divider(),
        if (widget.controller.platformLockAvailable == false) ...[
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.info_outline),
            title: Text('Session lock notifications unavailable'),
            subtitle: Text(
              'Lock NULL manually before leaving this desktop. The inactivity timer remains active.',
            ),
          ),
          const Divider(),
        ],
        const ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.lock_clock_outlined),
          title: Text('Automatic lock'),
          subtitle: Text(
            'After 5 minutes of inactivity; when the app backgrounds.',
          ),
        ),
        const Divider(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.cloud_off_outlined),
          title: const Text('Cloud sync and devices'),
          subtitle: const Text(
            'Optional sync, conflicts and session management',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/sync'),
        ),
        const Divider(),
        const ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.content_paste_outlined),
          title: Text('Clipboard'),
          subtitle: Text(
            'Copy buttons clear their value after 30 seconds if unchanged. OS clipboard history may retain copies.',
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Development preview. Use synthetic data only until independent security review and release validation are complete.',
          style: TextStyle(color: c.muted, height: 1.6),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: widget.controller.lock,
          icon: const Icon(Icons.lock_outline),
          label: const Text('Lock vault'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) => _build(context),
  );
  Widget _build(BuildContext context) {
    final c = VaultColors.of(context);
    final items = widget.controller.items;
    final visible = _visible(items);
    VaultItem? selected;
    for (final item in visible) {
      if (item.id == _selected) selected = item;
    }
    selected ??= visible.isEmpty ? null : visible.first;
    if (!c.phone) {
      return Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: VaultDesign.maxWidth),
            child: LayoutBuilder(
              builder: (context, box) => Row(
                children: [
                  _sidebar(items, box.maxWidth < 1100 ? 190 : 232),
                  Expanded(
                    child: Column(
                      children: [
                        Container(
                          height: 76,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            border: Border(bottom: BorderSide(color: c.rule)),
                          ),
                          child: Row(
                            children: [
                              Expanded(child: _searchField()),
                              const SizedBox(width: 16),
                              FilledButton.icon(
                                key: const ValueKey('new-item'),
                                onPressed: () => newItem(),
                                icon: const Icon(Icons.add),
                                label: const Text('New item'),
                              ),
                              const SizedBox(width: 12),
                              IconButton(
                                tooltip: 'Change colour theme',
                                onPressed: widget.onTheme,
                                icon: const Icon(Icons.brightness_6_outlined),
                              ),
                              IconButton(
                                key: const ValueKey('lock-vault'),
                                tooltip: 'Lock vault',
                                onPressed: widget.controller.lock,
                                icon: const Icon(Icons.lock_outline),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: _view == 'settings'
                              ? _settings()
                              : Row(
                                  children: [
                                    Container(
                                      width: box.maxWidth < 1100 ? 270 : 360,
                                      decoration: BoxDecoration(
                                        border: Border(
                                          right: BorderSide(color: c.rule),
                                        ),
                                      ),
                                      child: _itemList(items, phone: false),
                                    ),
                                    Expanded(
                                      child: VaultDetail(
                                        item: selected,
                                        controller: widget.controller,
                                        clipboard: widget.clipboard,
                                        onEdit: _edit,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return PopScope(
      canPop: _view == 'home',
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          setState(() => _view = _view == 'detail' ? 'list' : 'home');
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    if (_view != 'home')
                      IconButton(
                        tooltip: 'Back',
                        onPressed: () => setState(
                          () => _view = _view == 'detail' ? 'list' : 'home',
                        ),
                        icon: const Icon(Icons.arrow_back),
                      ),
                    const NullBrandIcon(size: 24),
                    const SizedBox(width: 8),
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
                      tooltip: 'Change colour theme',
                      onPressed: widget.onTheme,
                      icon: const Icon(Icons.brightness_6_outlined),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      key: const ValueKey('lock-vault'),
                      tooltip: 'Lock vault',
                      onPressed: widget.controller.lock,
                      icon: const Icon(Icons.lock_outline),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      key: const ValueKey('new-item'),
                      style: IconButton.styleFrom(foregroundColor: c.onAccent),
                      tooltip: 'New item',
                      onPressed: () => newItem(
                        type: _filter == 'folders' ? 'folder' : 'login',
                      ),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: switch (_view) {
                  'home' => _home(items),
                  'settings' => _settings(),
                  'detail' => VaultDetail(
                    item: selected,
                    controller: widget.controller,
                    clipboard: widget.clipboard,
                    onEdit: _edit,
                  ),
                  _ => _itemList(items, phone: true),
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: NavigationBar(
                    height: 72,
                    backgroundColor: c.surface,
                    indicatorColor: c.accent,
                    selectedIndex: _view == 'settings'
                        ? 2
                        : _filter == 'folders'
                        ? 1
                        : 0,
                    onDestinationSelected: (index) {
                      widget.controller.touch();
                      if (index == 0) {
                        setState(() {
                          _view = 'home';
                          _filter = 'all';
                          _selected = null;
                          _search.clear();
                        });
                      } else if (index == 1) {
                        _setFilter('folders');
                      } else {
                        setState(() => _view = 'settings');
                      }
                    },
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.grid_view_outlined),
                        label: 'Vault',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.folder_outlined),
                        label: 'Folders',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.tune),
                        label: 'Settings',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class VaultDetail extends StatefulWidget {
  const VaultDetail({
    super.key,
    required this.item,
    required this.controller,
    required this.clipboard,
    required this.onEdit,
  });
  final VaultItem? item;
  final VaultController controller;
  final SecureClipboard clipboard;
  final void Function(VaultItem) onEdit;
  @override
  State<VaultDetail> createState() => _VaultDetailState();
}

class _VaultDetailState extends State<VaultDetail> {
  final Set<String> _revealed = {};
  @override
  void didUpdateWidget(covariant VaultDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item?.id != widget.item?.id) _revealed.clear();
  }

  Future<void> _copy(String value) async {
    widget.controller.touch();
    final copied = await widget.clipboard.copy(value);
    if (mounted && widget.controller.isUnlocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            copied
                ? 'Copied. Clears after 30 seconds if unchanged.'
                : 'Could not copy this value.',
          ),
        ),
      );
    }
  }

  Future<void> _delete(VaultItem item) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(item.type == 'folder' ? 'Delete folder?' : 'Delete item?'),
        content: Text(
          item.type == 'folder'
              ? 'Its direct children will move to the root.'
              : 'This item will be removed from your vault.',
        ),
        actions: [
          TextButton(
            onPressed: () => context.pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => context.pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes == true) await widget.controller.remove(item.id);
  }

  @override
  Widget build(BuildContext context) {
    final c = VaultColors.of(context);
    final item = widget.item;
    if (item == null) {
      return ColoredBox(
        color: c.surface,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              'Select an item to see its details.',
              style: TextStyle(color: c.muted),
            ),
          ),
        ),
      );
    }
    String folder = 'No folder';
    for (final entry in widget.controller.items) {
      if (entry.id == item.folderId) folder = entry.title;
    }
    return ColoredBox(
      color: c.surface,
      child: ListView(
        key: const ValueKey('item-detail-scroll'),
        padding: EdgeInsets.all(c.phone ? 24 : 40),
        children: [
          Row(
            children: [
              Icon(Icons.folder_outlined, size: 16, color: c.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  folder,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.muted, fontSize: 13),
                ),
              ),
              IconButton(
                tooltip: item.favourite ? 'Remove favourite' : 'Add favourite',
                onPressed: widget.controller.busy
                    ? null
                    : () => widget.controller.save(
                        item.copyWith(favourite: !item.favourite),
                      ),
                icon: Icon(
                  item.favourite
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                ),
              ),
              OutlinedButton(
                onPressed: () => widget.onEdit(item),
                child: const Text('Edit'),
              ),
            ],
          ),
          const SizedBox(height: 32),
          Text(
            item.title,
            key: const ValueKey('detail-title'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            itemTypeLabels[item.type] ?? 'Item',
            style: TextStyle(color: c.muted, fontSize: 13),
          ),
          const SizedBox(height: 32),
          for (final field in fieldsForType(item.type))
            if (item.fields[field]?.isNotEmpty == true) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            itemFieldLabels[field]!,
                            style: TextStyle(color: c.muted, fontSize: 13),
                          ),
                          const SizedBox(height: 10),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 240),
                            child: SingleChildScrollView(
                              child: Text(
                                secretFields.contains(field) &&
                                        !_revealed.contains(field)
                                    ? '••••••••••••••••'
                                    : item.fields[field]!,
                                key: ValueKey('value-$field'),
                                style:
                                    secretFields.contains(field) ||
                                        field == 'publicKey'
                                    ? secretStyle(context)
                                    : TextStyle(color: c.ink, height: 1.6),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (secretFields.contains(field))
                      IconButton(
                        tooltip: _revealed.contains(field)
                            ? 'Hide ${itemFieldLabels[field]}'
                            : 'Reveal ${itemFieldLabels[field]}',
                        onPressed: () {
                          widget.controller.touch();
                          setState(() {
                            if (!_revealed.add(field)) _revealed.remove(field);
                          });
                        },
                        icon: Icon(
                          _revealed.contains(field)
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                      ),
                    IconButton(
                      tooltip: 'Copy ${itemFieldLabels[field]}',
                      onPressed: () => _copy(item.fields[field]!),
                      icon: const Icon(Icons.copy_outlined, size: 18),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
            ],
          if ((item.fields['totp'] ?? '').isNotEmpty)
            TotpCode(
              key: ValueKey('totp-${item.id}'),
              input: item.fields['totp']!,
              controller: widget.controller,
              clipboard: widget.clipboard,
            ),
          if (item.tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: item.tags
                    .map(
                      (tag) => Chip(
                        label: Text(
                          tag,
                          style: TextStyle(color: c.muted, fontSize: 12),
                        ),
                        backgroundColor: c.raised,
                        side: BorderSide(color: c.rule),
                      ),
                    )
                    .toList(),
              ),
            ),
          const SizedBox(height: 24),
          Text(
            'Available offline. Changes stay on this device.',
            style: TextStyle(color: c.muted, fontSize: 12),
          ),
          const SizedBox(height: 32),
          if (widget.controller.error != null) ...[
            Text(
              widget.controller.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 16),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: widget.controller.busy ? null : () => _delete(item),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: Text(
                item.type == 'folder' ? 'Delete folder' : 'Delete item',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
