part of 'lua_manager.dart';

class _WorkshopEmpty extends StatelessWidget {
  const _WorkshopEmpty({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 52),
    child: Column(
      spacing: 12,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 40, color: Theme.of(context).colorScheme.primary),
        Text(label, style: Theme.of(context).textTheme.titleSmall),
      ],
    ),
  );
}

enum _InstallState {
  conflict('本地 ID 冲突'),
  incompatible('不兼容'),
  install('安装'),
  update('更新'),
  installed('已安装');

  const _InstallState(this.label);
  final String label;
  bool get canInstall => this == install || this == update;
}

_InstallState _workshopStatus(WorkshopEntry entry, LuaScript? local) {
  if (local != null && local.workshopDigest == null) return .conflict;
  if (!entry.compatible) return .incompatible;
  if (local == null) return .install;
  if (local.workshopDigest != entry.sha256 && entry.newerThan(local.version)) {
    return .update;
  }
  return .installed;
}

class _WorkshopList extends StatefulWidget {
  const _WorkshopList({required this.catalog, required this.open});
  final WorkshopCatalog catalog;
  final ValueChanged<WorkshopEntry> open;

  @override
  State<_WorkshopList> createState() => _WorkshopListState();
}

class _WorkshopListState extends State<_WorkshopList> {
  final _search = TextEditingController();
  String? _category;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final catalog = widget.catalog;
    final scheme = Theme.of(context).colorScheme;
    final query = _search.text.trim().toLowerCase();
    final category =
        catalog.categories.containsKey(_category) ||
            (_category == '#featured' && catalog.featured.isNotEmpty)
        ? _category
        : null;
    final matches = catalog.plugins.where((e) {
      if (category == '#featured') {
        if (!catalog.featured.contains(e.id)) return false;
      } else if (category != null && category != e.category) {
        return false;
      }
      return query.isEmpty ||
          [e.name, e.author, e.id, e.description].any(
            (text) => text.toLowerCase().contains(query),
          );
    }).toList();
    final local = {
      for (final script in LuaService.instance.scripts) script.id: script,
    };
    return CustomScrollView(
      key: const PageStorageKey('lua-workshop-list'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Row(
                  spacing: 4,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('workshop-search'),
                        controller: _search,
                        textInputAction: TextInputAction.search,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          isDense: true,
                          filled: true,
                          fillColor: scheme.surfaceContainerLow,
                          prefixIcon: const Icon(Icons.search, size: 20),
                          hintText: '搜索脚本',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                          suffixIcon: _search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: '清空',
                                  onPressed: () => setState(_search.clear),
                                  icon: const Icon(Icons.close, size: 18),
                                ),
                        ),
                      ),
                    ),
                    if (catalog.offline)
                      const Tooltip(
                        message: '离线缓存',
                        child: Icon(Icons.cloud_off_outlined, size: 18),
                      ),
                    IconButton(
                      tooltip: '刷新',
                      onPressed: catalog.loading ? null : catalog.refresh,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
                if (catalog.loading)
                  const LinearProgressIndicator(minHeight: 2),
                if (catalog.categories.isNotEmpty)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      spacing: 6,
                      children: [
                        for (final item in <String?, String>{
                          null: '全部',
                          if (catalog.featured.isNotEmpty) '#featured': '精选',
                          ...catalog.categories,
                        }.entries)
                          ChoiceChip(
                            selected: category == item.key,
                            label: Text(item.value),
                            showCheckmark: false,
                            onSelected: (_) =>
                                setState(() => _category = item.key),
                          ),
                      ],
                    ),
                  ),
                Text(
                  context.l10n.workshopDisclaimer,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (matches.isEmpty && !catalog.loading)
          SliverToBoxAdapter(
            child: catalog.error != null && !catalog.loaded
                ? Column(
                    children: [
                      const _WorkshopEmpty(
                        icon: Icons.cloud_off_outlined,
                        label: '无法加载创意工坊',
                      ),
                      OutlinedButton(
                        onPressed: catalog.refresh,
                        child: const Text('重试'),
                      ),
                    ],
                  )
                : _WorkshopEmpty(
                    icon: Icons.storefront_outlined,
                    label: query.isNotEmpty ? '没有匹配的脚本' : '暂无脚本',
                  ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              24 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            sliver: SliverList.separated(
              itemCount: matches.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final entry = matches[index];
                final status = _workshopStatus(entry, local[entry.id]);
                return Material(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: ValueKey('workshop-entry-${entry.id}'),
                    onTap: () => widget.open(entry),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 6,
                        children: [
                          Row(
                            spacing: 6,
                            children: [
                              if (catalog.featured.contains(entry.id))
                                Icon(
                                  Icons.star_rounded,
                                  color: scheme.primary,
                                  size: 18,
                                ),
                              Expanded(
                                child: Text(
                                  entry.name,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                status.label,
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(color: scheme.primary),
                              ),
                              const Icon(Icons.chevron_right_rounded, size: 18),
                            ],
                          ),
                          Text(
                            '${entry.author}  /  v${entry.version}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (entry.description.isNotEmpty)
                            Text(
                              entry.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _WorkshopDetails extends StatefulWidget {
  const _WorkshopDetails({required this.entry, required this.catalog});
  final WorkshopEntry entry;
  final WorkshopCatalog catalog;

  @override
  State<_WorkshopDetails> createState() => _WorkshopDetailsState();
}

class _WorkshopDetailsState extends State<_WorkshopDetails> {
  bool _busy = false;
  String? _error;
  String? _source;

  Future<void> _act(bool view, LuaScript? previous) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final entry = widget.entry;
    try {
      final source = _source ??= await widget.catalog.source(entry);
      if (!mounted) return;
      if (view) {
        await showDialog<void>(
          context: context,
          builder: (_) =>
              _LuaEditor(initial: source, readOnlyTitle: entry.name),
        );
      } else {
        if (previous != null) {
          final ok = await _confirm(
            context,
            title: '更新「${entry.name}」至 v${entry.version}？',
            action: '更新并停用',
          );
          if (!ok || !mounted) return;
        }
        await widget.catalog.install(
          entry,
          source,
          previousDigest: previous?.workshopDigest,
        );
        if (mounted) Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = _errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final local = LuaService.instance.scripts
        .where((s) => s.id == entry.id)
        .firstOrNull;
    final status = _workshopStatus(entry, local);
    const labels = {
      'ios': 'iOS',
      'android': 'Android',
      'windows': 'Windows',
      'macos': 'macOS',
    };
    final theme = Theme.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(entry.name),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Text('${entry.author}  /  v${entry.version}'),
            Text(entry.description),
            Text(entry.platforms.map((p) => labels[p] ?? p).join(' / ')),
            Text('SDK ≥ ${entry.minSdk}'),
            const Divider(height: 1),
            Text('权限', style: theme.textTheme.titleSmall),
            if (entry.permissions.isEmpty) const Text('无额外权限'),
            for (final permission in entry.permissions)
              Row(
                spacing: 8,
                children: [
                  const Icon(Icons.shield_outlined, size: 17),
                  Expanded(child: Text(_permissions[permission] ?? permission)),
                ],
              ),
            if (entry.changelog.isNotEmpty) ...[
              Text('更新日志', style: theme.textTheme.titleSmall),
              Text(entry.changelog),
            ],
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            if (_error case final message?) _ErrorRow(message: message),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
        TextButton(
          onPressed: _busy ? null : () => _act(true, local),
          child: const Text('查看源码'),
        ),
        FilledButton(
          onPressed: _busy || !status.canInstall
              ? null
              : () => _act(false, local),
          child: Text(status.label),
        ),
      ],
    );
  }
}
