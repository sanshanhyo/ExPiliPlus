import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/pages/member/widget/mobile_member_shell.dart';
import 'package:ex_piliplus/pages/whisper/widgets/swipe_session.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

/// Identity is independent of the visible index in a filtered list.
class MobileBlockRule {
  const MobileBlockRule(
    this.id,
    this.label,
    this.remove, {
    this.edit,
    this.extra,
  });
  final Object id;
  final String label;
  final String? extra;
  final Future<void> Function() remove;
  final VoidCallback? edit;
}

class MobileRuleGroup {
  const MobileRuleGroup(this.name, this.icon, this.rules);
  final String name;
  final IconData icon;
  final List<MobileBlockRule> rules;
}

class MobileRules extends StatefulWidget {
  const MobileRules({
    super.key,
    required this.tabs,
    required this.groups,
    required this.add,
    this.settings,
  });
  final TabController tabs;
  final List<MobileRuleGroup> groups;
  final VoidCallback add;
  final VoidCallback? settings;
  @override
  State<MobileRules> createState() => _MobileRulesState();
}

class _MobileRulesState extends State<MobileRules> {
  final _selected = <Object>{};
  final _text = TextEditingController();
  bool _search = false, _busy = false;
  String _query = '';
  late int _tab = widget.tabs.index;

  @override
  void initState() {
    super.initState();
    widget.tabs.addListener(_switch);
  }

  @override
  void dispose() {
    _text.dispose();
    widget.tabs.removeListener(_switch);
    super.dispose();
  }

  void _switch() {
    if (widget.tabs.index == _tab) return;
    setState(() {
      _tab = widget.tabs.index;
      _selected.clear();
    });
  }

  List<MobileBlockRule> _filtered(int index) {
    final values = widget.groups[index].rules;
    if (_query.isEmpty) return values;
    return values
        .where(
          (r) =>
              r.label.toLowerCase().contains(_query) ||
              (r.extra?.contains(_query) ?? false),
        )
        .toList();
  }

  void _toggle(Object key) => setState(() {
    if (!_selected.add(key)) _selected.remove(key);
  });

  void _close() {
    if (_busy) return;
    setState(() {
      if (_selected.isNotEmpty) {
        _selected.clear();
      } else {
        _search = false;
        _query = '';
        _text.clear();
      }
    });
  }

  Future<void> _delete(List<MobileBlockRule> items) async {
    if (_busy || items.isEmpty) return;
    final l = context.l10n;
    if (!await showConfirmDialog(
          context: context,
          actionType: ConfirmAction.delete,
          title: Text(
            items.length == 1 ? l.danmakuDeleteRuleConfirm : l.commonDelete,
          ),
          content: Text(
            items.length == 1
                ? items.first.label
                : l.commonSelectedCount(items.length),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ) ||
        !mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      for (final item in items) {
        if (!mounted) break;
        await item.remove();
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _selected.clear();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, colors = ColorScheme.of(context);
    final selecting = _selected.isNotEmpty;
    final effects = VisualEffects.of(context);
    return PopScope(
      canPop: !_busy && !selecting && !_search,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: Scaffold(
        appBar: LibraryAppBar(
          leading: selecting || _search
              ? IconButton(
                  onPressed: _busy ? null : _close,
                  icon: const Icon(Icons.close),
                  tooltip: l.commonCancel,
                )
              : null,
          title: selecting
              ? Text(l.commonSelectedCount(_selected.length))
              : _search
              ? TextField(
                  controller: _text,
                  autofocus: true,
                  onChanged: (s) =>
                      setState(() => _query = s.trim().toLowerCase()),
                  decoration: glassInput(
                    context,
                    InputDecoration(hintText: l.commonSearch, isDense: true),
                    radius: 22,
                  ),
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(l.danmakuBlockTitle),
                ),
          actions: selecting
              ? [
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(
                            () => _selected.addAll(
                              _filtered(_tab).map((e) => e.id),
                            ),
                          ),
                    child: Text(l.commonSelectAll),
                  ),
                ]
              : _search
              ? []
              : [
                  if (widget.settings != null)
                    IconButton(
                      onPressed: widget.settings,
                      tooltip: l.liveDanmakuGlobalBlock,
                      icon: const Icon(Icons.tune_rounded),
                    ),
                  IconButton(
                    onPressed: () => setState(() => _search = true),
                    tooltip: l.commonSearch,
                    icon: const Icon(Icons.search),
                  ),
                  IconButton(
                    onPressed: widget.add,
                    tooltip: l.commonAdd,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(56),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: IgnorePointer(
                ignoring: _busy,
                child: TabBar(
                  controller: widget.tabs,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 5),
                  labelStyle: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                  labelColor: colors.onSurface,
                  unselectedLabelColor: colors.onSurfaceVariant,
                  dividerHeight: 0,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicatorAnimation: effects.reduced
                      ? TabIndicatorAnimation.linear
                      : TabIndicatorAnimation.elastic,
                  indicator: MobileProfileIndicator(
                    const AlwaysStoppedAnimation(1.0),
                    colors.onSurface,
                    !effects.blur || MediaQuery.highContrastOf(context),
                  ),
                  tabs: [
                    for (final g in widget.groups)
                      Tab(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            l.danmakuBlockTabCount(g.rules.length, g.name),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: AbsorbPointer(
            absorbing: _busy,
            child: TabBarView(
              controller: widget.tabs,
              children: [
                for (var i = 0; i < widget.groups.length; i++) _list(i),
              ],
            ),
          ),
        ),
        bottomNavigationBar: selecting
            ? LibraryBottomBar(
                child: TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _delete(
                          _filtered(_tab)
                              .where((r) => _selected.contains(r.id))
                              .toList(),
                        ),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l.commonDelete),
                  style: TextButton.styleFrom(foregroundColor: colors.error),
                ),
              )
            : null,
      ),
    );
  }

  Widget _list(int index) {
    final items = _filtered(index), group = widget.groups[index];
    if (items.isEmpty) {
      return HttpError(
        isSliver: false,
        scene: _query.isEmpty ? null : GlassScene.search,
      );
    }
    final colors = ColorScheme.of(context), l = context.l10n;
    final selecting = _tab == index && _selected.isNotEmpty;
    return ListView.separated(
      key: PageStorageKey((index, _query.isNotEmpty)),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        14,
        12,
        14,
        20 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 3),
      itemBuilder: (context, i) {
        final item = items[i];
        final selected = selecting && _selected.contains(item.id);
        void toggle() {
          FocusScope.of(context).unfocus();
          _toggle(item.id);
        }

        void remove() => _delete([item]);
        final tile = Material(
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          color: selected
              ? colors.primaryContainer
              : colors.surfaceContainerLow,
          child: ListTile(
            contentPadding: const EdgeInsets.only(left: 16, right: 6),
            minTileHeight: 68,
            leading: selecting
                ? Checkbox(value: selected, onChanged: (_) => toggle())
                : Icon(group.icon, size: 21, color: colors.primary),
            title: Text(
              item.label,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            subtitle: item.extra == null ? null : Text(item.extra!),
            onLongPress: toggle,
            onTap: selecting ? toggle : item.edit ?? toggle,
            trailing: selecting
                ? null
                : IconButton(
                    tooltip: l.commonDelete,
                    onPressed: remove,
                    icon: const Icon(Icons.delete_outline_rounded, size: 21),
                  ),
          ),
        );
        if (selecting) return tile;
        return SwipeSession(
          key: ValueKey(item.id),
          trailing: [
            if (item.edit case final edit?)
              (
                label: l.commonEdit,
                icon: Icons.edit_outlined,
                color: colors.primary,
                invoke: edit,
              ),
            (
              label: l.commonDelete,
              icon: Icons.delete_outline,
              color: colors.error,
              invoke: remove,
            ),
          ],
          child: tile,
        );
      },
    );
  }
}
