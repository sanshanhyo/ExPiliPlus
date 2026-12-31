import 'package:yuri/pages/main/widgets/mobile_studio_navigation.dart';

import 'dart:math' as math;

import 'package:get/get.dart';
import 'package:yuri/pages/studio/studio_group_view.dart';
import 'package:yuri/pages/home/widgets/desktop_home_shelf.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/http/search.dart';
import 'package:yuri/models_new/history/list.dart';
import 'package:yuri/models_new/search/search_trending/list.dart';
import 'package:yuri/pages/history/open_item.dart';
import 'package:yuri/pages/main/widgets/desktop_account_menu_actions.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/services/desktop_watch_history.dart';
import 'package:yuri/services/lua/lua_surface.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/desktop_chrome.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/storage_pref.dart';

/// Key the rows rather than recreating the feed when it crosses another row.
/// The active tab, scroll positions, search field and its focus survive edits.
class DesktopHomeModules extends StatelessWidget {
  const DesktopHomeModules({
    super.key,
    required this.header,
    required this.feed,
    required this.layout,
    this.search,
  });

  final Widget header;
  final Widget feed;
  final Widget? search;
  final StudioLayout layout;

  @override
  Widget build(BuildContext context) => HomeModuleStack(
    items: layout.items(StudioArea.home),
    tree: layout.tree(StudioArea.home),
    gap: layout.gap(StudioArea.home)?.toDouble() ?? 0,
    header: header,
    feed: feed,
    modules: homeModuleWidgets(layout, search: search),
  );
}

/// The module bodies are shared. Only the desktop shell uses fixed-height
/// strips; mobile inserts these widgets in the recommendation scroll view.
Map<String, Widget> homeModuleWidgets(
  StudioLayout layout, {
  Widget? search,
}) => {
  if (search != null)
    'search': Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: search,
    ),
  for (final slot in layout.resolvedItems(StudioArea.home))
    if (StudioLayout.isScript(slot))
      slot: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: LuaSurface(id: StudioLayout.scriptId(slot)),
      ),
  'quick': const _QuickLinks(),
  'recent': const _ContinueWatching(),
  'popular': const _Trending(),
  for (final kind in DesktopHomeShelf.kinds) kind: DesktopHomeShelf(kind: kind),
  'gap': const SizedBox(height: 20),
  'divider': const Divider(height: 8, indent: 16, endIndent: 16),
};

class HomeModuleStack extends StatelessWidget {
  const HomeModuleStack({
    super.key,
    required this.items,
    required this.header,
    required this.feed,
    required this.modules,
    this.tree,
    this.gap = 0,
  });

  final List<String>? items;
  final Widget header;
  final Widget feed;
  final Map<String, Widget> modules;
  final StudioGroup? tree;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final Iterable<Object> nodes =
        tree?.children ??
        <String>{
          if (items?.contains('header') != true) 'header',
          ...?items,
          'feed',
        };
    // Keep header and feed as keyed siblings. Bound each optional strip so
    // stacking many shelves never overflows or pushes the feed off screen.
    final parts = <Object>[];
    var pending = <Object>[];
    void flush() {
      if (pending.isEmpty) return;
      parts.add(StudioGroup(horizontal: false, children: pending));
      pending = [];
    }

    for (final node in nodes) {
      if (node == 'header' || node == 'feed') {
        flush();
        parts.add(node);
      } else if (node is StudioGroup ||
          modules.containsKey(StudioLayout.kind(node as String))) {
        pending.add(node);
      }
    }
    flush();
    return LayoutBuilder(
      builder: (context, constraints) {
        final extra = math.max(
          0.0,
          constraints.maxHeight -
              (StudioLayout.mobile ? 104 : DesktopChrome.headerHeight),
        );
        final spacing = math.min(gap, extra / (2 * parts.length));
        final maxStripHeight =
            (extra - spacing * (parts.length - 1)) *
            .65 /
            math.max(1, parts.length - 2);
        return Column(
          spacing: spacing,
          children: [
            for (final part in parts)
              if (part == 'feed')
                Expanded(key: const ValueKey('feed'), child: feed)
              else if (part == 'header')
                KeyedSubtree(key: const ValueKey('header'), child: header)
              else if (part is StudioGroup)
                ConstrainedBox(
                  key: ValueKey(part.leaves.first),
                  constraints: BoxConstraints(maxHeight: maxStripHeight),
                  child: SingleChildScrollView(
                    primary: false,
                    child: StudioGroupView(
                      group: part,
                      minColumnWidth: StudioLayout.mobile ? 156 : 198,
                      gap: gap,
                      itemBuilder: (id) =>
                          modules[StudioLayout.kind(id)] ??
                          const SizedBox.shrink(),
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}

class _Shelf extends StatelessWidget {
  const _Shelf({required this.children, this.height = 46, this.leading});
  final List<Widget> children;
  final double height;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: SizedBox(
      height: height,
      child: Row(
        spacing: 10,
        children: [
          ?leading,
          Expanded(
            child: ListView.separated(
              primary: false,
              scrollDirection: Axis.horizontal,
              itemCount: children.length,
              itemBuilder: (_, i) => Center(child: children[i]),
              separatorBuilder: (_, _) => const SizedBox(width: 8),
            ),
          ),
        ],
      ),
    ),
  );
}

class _QuickLinks extends StatelessWidget {
  const _QuickLinks();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget link(IconData icon, String text, DesktopAccountMenuAction action) =>
        FilledButton.tonalIcon(
          onPressed: () => StudioLayout.mobile
              ? openMobileShortcut(action.name)
              : DesktopAccountMenuActions.invoke(context, action),
          icon: Icon(icon, size: 17),
          label: Text(text, maxLines: 1),
        );
    return _Shelf(
      children: [
        link(Icons.watch_later_outlined, l10n.mineWatchLater, .watchLater),
        link(Icons.history_rounded, l10n.mineWatchHistory, .history),
        link(Icons.star_border_rounded, l10n.memberTabFavorites, .favorites),
        link(Icons.download_outlined, l10n.mineDownloads, .offline),
        link(Icons.settings_outlined, l10n.settingsTitle, .settings),
      ],
    );
  }
}

class _ContinueWatching extends StatefulWidget {
  const _ContinueWatching();

  @override
  State<_ContinueWatching> createState() => _ContinueWatchingState();
}

class _ContinueWatchingState extends State<_ContinueWatching> {
  final history = DesktopWatchHistory.instance;
  bool _retained = false;

  @override
  void initState() {
    super.initState();
    if (StudioLayout.mobile) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _retained = true;
        history.retainMobileShelf();
      });
    }
  }

  @override
  void dispose() {
    if (_retained) history.releaseMobileShelf();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: history,
    builder: (context, _) {
      final mobile = StudioLayout.mobile;
      final header = TextButton.icon(
        onPressed: () => mobile
            ? openMobileShortcut('history')
            : DesktopAccountMenuActions.invoke(context, .history),
        icon: const Icon(Icons.history_rounded, size: 20),
        label: Text(context.l10n.statisticsContinueWatching),
      );
      return _Shelf(
        height: 66,
        leading: mobile ? null : header,
        children: [
          if (mobile) header,
          for (final item in history.resumableVideos.take(10))
            _RecentVideo(item: item),
        ],
      );
    },
  );
}

class _RecentVideo extends StatelessWidget {
  const _RecentVideo({required this.item});
  final HistoryItemModel item;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final duration = item.duration ?? 0;
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => HistoryItemNavigation.open(context, item),
        child: SizedBox(
          width: 236,
          height: 54,
          child: Row(
            children: [
              Stack(
                children: [
                  NetworkImgLayer(src: item.cover, width: 96, height: 54),
                  if (duration > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: LinearProgressIndicator(
                        value: (item.progress ?? 0) / duration,
                        minHeight: 3,
                        stopIndicatorColor: Colors.transparent,
                      ),
                    ),
                ],
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    item.title!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge,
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

class _Trending extends StatelessWidget {
  const _Trending();

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: GStorage.setting.watch(key: SettingBoxKey.enableHotKey),
    builder: (context, _) => !Pref.enableTrending
        ? const SizedBox.shrink()
        : ValueListenableBuilder(
            valueListenable: Accounts.recommendRevision,
            builder: (context, revision, _) =>
                _TrendingForAccount(key: ValueKey(revision)),
          ),
  );
}

class _TrendingForAccount extends StatefulWidget {
  const _TrendingForAccount({super.key});

  @override
  State<_TrendingForAccount> createState() => _TrendingForAccountState();
}

class _TrendingForAccountState extends State<_TrendingForAccount> {
  late final _trends = _load();

  Future<List<SearchTrendingItemModel>> _load() async {
    if (!Pref.enableTrending) return const [];
    final response = await SearchHttp.searchTrending(limit: 10);
    return response.dataOrNull?.list ?? const [];
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _trends,
    builder: (context, snapshot) {
      final items = snapshot.data;
      if (items == null || items.isEmpty) return const SizedBox.shrink();
      return _Shelf(
        leading: Icon(
          Icons.local_fire_department_rounded,
          color: ColorScheme.of(context).primary,
          semanticLabel: context.l10n.searchTrending,
        ),
        children: [
          for (final (index, item) in items.indexed)
            TextButton.icon(
              onPressed: () => Get.toNamed(
                '/searchResult',
                parameters: {'keyword': item.keyword},
              ),
              icon: Text(
                '${index + 1}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: index < 3 ? ColorScheme.of(context).error : null,
                ),
              ),
              label: Text(item.showName),
            ),
        ],
      );
    },
  );
}
