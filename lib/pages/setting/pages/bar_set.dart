import 'package:yuri/common/widgets/button/desktop_back_button.dart';
import 'package:yuri/pages/setting/pages/mobile_tools.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/pages/setting/desktop/settings_restart_notice.dart';
import 'package:yuri/common/widgets/pair.dart';
import 'package:yuri/common/widgets/reorder_mixin.dart';
import 'package:yuri/models/common/enum_with_label.dart';
import 'package:yuri/models/common/home_tab_type.dart';
import 'package:yuri/models/common/nav_bar_config.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class BarSetPage extends StatefulWidget {
  const BarSetPage({super.key, this.arguments});

  final Map<String, dynamic>? arguments;

  @override
  State<BarSetPage> createState() => _BarSetPageState();
}

class _BarSetPageState extends State<BarSetPage> with ReorderMixin {
  late final String key;
  late final String title;
  late final List<Pair<EnumWithLabel, bool>> list;
  late EdgeInsets padding;

  @override
  void initState() {
    super.initState();
    final Map<String, dynamic> args = widget.arguments ?? Get.arguments;
    key = args['key'];
    title = args['title'];
    final stored = GStorage.setting.get(key);
    final List? cache =
        args['cachedOrder'] ??
        (key == SettingBoxKey.navBarSort
            ? Pref.navigationBars.map((bar) => bar.index).toList()
            : stored is List
            ? stored
            : null);
    list = (args['defaultBars'] as List<EnumWithLabel>)
        .map((e) => Pair(first: e, second: cache?.contains(e.index) ?? true))
        .toList();
    if (cache != null && cache.isNotEmpty) {
      final cacheIndex = {for (int i = 0; i < cache.length; i++) cache[i]: i};
      list.sort((a, b) {
        final indexA = cacheIndex[a.first.index] ?? cacheIndex.length;
        final indexB = cacheIndex[b.first.index] ?? cacheIndex.length;
        return indexA.compareTo(indexB);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final viewPad = MediaQuery.viewPaddingOf(context);
    padding = .only(top: 10, right: viewPad.right + 34, bottom: viewPad.bottom);
  }

  Future<void> saveEdit() async {
    final selected = list
        .where((e) => e.second)
        .map((e) => e.first.index)
        .toList();
    final settings = <String, dynamic>{key: selected};
    if (key == SettingBoxKey.navBarSort &&
        selected.isNotEmpty &&
        !selected.contains(Pref.defaultHomePageIndex)) {
      settings[SettingBoxKey.defaultHomePage] = selected.first;
    }
    await GStorage.setting.putAll(settings);
    if (!mounted) return;
    showSettingsRestartNotice(
      context,
      message: context.l10n.settingsSavedNextLaunch,
    );
  }

  Future<void> onReset() async {
    await GStorage.setting.delete(key);
    if (!mounted) return;
    showSettingsRestartNotice(
      context,
      message: context.l10n.settingsResetNextLaunch,
    );
    Navigator.of(context).pop();
  }

  void onReorderItem(int oldIndex, int newIndex) {
    list.insert(newIndex, list.removeAt(oldIndex));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (PlatformUtils.isMobile) return _mobile(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        leading: DesktopBackButton.leading(context),
        title: Text(context.l10n.settingsEditTitle(title)),
        actions: [
          TextButton(
            onPressed: onReset,
            child: Text(context.l10n.settingsReset),
          ),
          TextButton(
            onPressed: saveEdit,
            child: Text(context.l10n.settingsSave),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: ReorderableListView(
        onReorderItem: onReorderItem,
        proxyDecorator: proxyDecorator,
        footer: Padding(
          padding: padding,
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(context.l10n.settingsLongPressToReorder),
          ),
        ),
        children: list
            .map(
              (e) => CheckboxListTile(
                key: ValueKey(e.hashCode),
                value: e.second,
                onChanged: (bool? value) {
                  e.second = value!;
                  setState(() {});
                },
                title: Text(
                  switch (e.first) {
                    final HomeTabType type => type.localizedLabel(context.l10n),
                    final NavigationBarType type => type.localizedLabel(
                      context.l10n,
                    ),
                    _ => e.first.label,
                  },
                ),
                secondary: const Icon(Icons.drag_indicator_rounded),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _mobile(BuildContext context) {
    final l = context.l10n;
    final colors = ColorScheme.of(context);
    final active = list.where((e) => e.second).toList();
    final other = list.where((e) => !e.second).toList();
    void change(Pair<EnumWithLabel, bool> e, bool value) {
      if (!value && active.length <= 1) return;
      setState(() {
        list.remove(e);
        e.second = value;
        list.add(e);
      });
    }

    void reorder(int from, int to) {
      setState(() {
        active.insert(to, active.removeAt(from));
        list
          ..clear()
          ..addAll(active)
          ..addAll(other);
      });
    }

    Widget row(Pair<EnumWithLabel, bool> e, int i) {
      final enabled = e.second;
      final label = barLabel(context, e.first);
      final toggle = enabled && active.length <= 1
          ? null
          : () => change(e, !enabled);
      return Material(
        key: ValueKey(e.first),
        color: colors.surfaceContainer,
        child: ListTile(
          onTap: toggle,
          leading: IconButton(
            tooltip: enabled ? l.commonRemove : l.settingsAdd,
            icon: Icon(
              enabled
                  ? Icons.remove_circle_outline
                  : Icons.add_circle_outline_rounded,
            ),
            color: enabled ? colors.error : colors.primary,
            onPressed: toggle,
          ),
          title: Text(label),
          trailing: enabled
              ? ReorderableDragStartListener(
                  index: i,
                  child: const SizedBox.square(
                    dimension: 44,
                    child: Icon(Icons.drag_handle_rounded),
                  ),
                )
              : null,
        ),
      );
    }

    Widget label(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 20, 8, 10),
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    );
    return Scaffold(
      appBar: toolAppBar(
        title: Text(
          key == SettingBoxKey.navBarSort
              ? l.settingsNavigationBarEditor
              : l.settingsHomeTabs,
        ),
        actions: [
          IconButton(
            tooltip: l.settingsReset,
            onPressed: onReset,
            icon: const Icon(Icons.restart_alt_rounded),
          ),
          IconButton.filledTonal(
            tooltip: l.settingsSave,
            onPressed: active.isEmpty ? null : saveEdit,
            icon: const Icon(Icons.check_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            BarLayoutPreview(items: active.map((e) => e.first).toList()),
            label(l.settingsBarEnabled),
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: ReorderableListView(
                primary: false,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                onReorderItem: reorder,
                children: [
                  for (var i = 0; i < active.length; i++) row(active[i], i),
                ],
              ),
            ),
            if (other.isNotEmpty) ...[
              label(l.settingsBarOther),
              ToolGroup(children: [for (final e in other) row(e, 0)]),
            ],
          ],
        ),
      ),
    );
  }
}
