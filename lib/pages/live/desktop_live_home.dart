import 'package:yuri/pages/common/filtered_page_footer.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/common/widgets/flutter/refresh_indicator.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/common/widgets/sliver/sliver_pinned_header.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models_new/live/live_feed_index/card_data_list_item.dart';
import 'package:yuri/pages/live/controller.dart';
import 'package:yuri/pages/live/widgets/desktop_live_card.dart';
import 'package:yuri/pages/live/widgets/desktop_live_hero.dart';
import 'package:yuri/pages/live_area/view.dart';
import 'package:yuri/pages/live_follow/view.dart';
import 'package:yuri/pages/rcmd/widgets/desktop_feed_layout.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/extension/theme_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/theme_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DesktopLiveHome extends StatefulWidget {
  const DesktopLiveHome({super.key, required this.controller});
  final LiveController controller;
  @override
  State<DesktopLiveHome> createState() => _DesktopLiveHomeState();
}

class _DesktopLiveHomeState extends State<DesktopLiveHome> {
  LiveController get c => widget.controller;
  @override
  Widget build(BuildContext context) {
    final color = ColorScheme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final inset = box.maxWidth < 640 ? 12.0 : 24.0;
        final padding = EdgeInsets.symmetric(horizontal: inset);
        // SliverLayoutBuilder runs on every scroll offset. Reuse the same
        // subtree so the pinned horizontal lists only rebuild on data changes.
        final filters = SliverPinnedHeader(
          backgroundColor: color.surface,
          child: Padding(padding: padding, child: Obx(() => _filters(context))),
        );
        return refreshIndicator(
          key: c.refreshKey,
          onRefresh: c.onRefresh,
          child: CustomScrollView(
            controller: c.scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Obx(() {
                  final rooms = c.featured.value;
                  return rooms.isEmpty
                      ? const SizedBox.shrink()
                      : DesktopLiveHero(
                          key: ValueKey(c.accountEpoch),
                          rooms: rooms,
                          scrollController: c.scrollController,
                        );
                }),
              ),
              SliverToBoxAdapter(
                child: Obx(() {
                  final follow = c.topState.value.first?.cardData?.myIdolV1;
                  if (follow == null) return const SizedBox.shrink();
                  final rooms =
                      follow.list
                          ?.where((room) => (room.roomid ?? 0) > 0)
                          .toList() ??
                      const <CardLiveItem>[];
                  return Padding(
                    padding: padding,
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                context.l10n.homeMyLiveFollowing,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () => showDesktopSidePanel(
                                context,
                                routeName: '/liveFollowPanel',
                                builder: (_) => const LiveFollowPage(),
                              ),
                              iconAlignment: IconAlignment.end,
                              icon: const Icon(Icons.chevron_right, size: 17),
                              label: Text(context.l10n.commonViewAll),
                            ),
                          ],
                        ),
                        if (rooms.isNotEmpty)
                          SizedBox(
                            height:
                                80 + MediaQuery.textScalerOf(context).scale(16),
                            child: _Strip(
                              controller: c.followController,
                              count: rooms.length,
                              builder: (context, i) => _Follow(room: rooms[i]),
                            ),
                          ),
                      ],
                    ),
                  );
                }),
              ),
              SliverLayoutBuilder(
                builder: (context, constraints) {
                  c.onTopHeightChanged(constraints.precedingScrollExtent);
                  return filters;
                },
              ),
              SliverPadding(
                padding: padding,
                sliver: ValueListenableBuilder<double>(
                  valueListenable: DesktopFeedLayout.instance,
                  builder: (context, width, _) {
                    final geometry = DesktopFeedGeometry(
                      width: box.maxWidth - inset * 2,
                      cardWidth: width,
                      textScaler: MediaQuery.textScalerOf(context),
                    );
                    final tileWidth =
                        (box.maxWidth -
                            inset * 2 -
                            DesktopFeedLayout.spacing *
                                (geometry.columns - 1)) /
                        geometry.columns;
                    final coverSize = Size(tileWidth, tileWidth * 9 / 16);
                    return Obx(() {
                      final state = c.loadingState.value;
                      if (state is Loading || c.areaBusy.value) {
                        return const SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 70),
                            child: Center(
                              child: GlassMotion.dots(),
                            ),
                          ),
                        );
                      }
                      if (state case Error(:final errMsg)) {
                        return HttpError(errMsg: errMsg, onReload: c.onReload);
                      }
                      final list = (state as Success<List?>).response;
                      if (list == null || list.isEmpty) {
                        return filteredPageFooter(
                          c,
                          HttpError(onReload: c.onReload),
                        );
                      }
                      return filteredPageFooter(
                        c,
                        SliverGrid.builder(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: geometry.columns,
                                crossAxisSpacing: DesktopFeedLayout.spacing,
                                mainAxisExtent: geometry.itemExtent,
                              ),
                          itemCount: list.length,
                          itemBuilder: (context, index) {
                            if (index == list.length - 1 &&
                                !c.isEnd &&
                                !c.isLoading) {
                              final generation = c.requestGeneration;
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted &&
                                    !c.isClosed &&
                                    c.requestGeneration == generation) {
                                  c.onLoadMore();
                                }
                              });
                            }
                            return DesktopLiveCard(
                              room: list[index] as CardLiveItem,
                              coverSize: coverSize,
                              firstFrame: c.showFirstFrame,
                            );
                          },
                        ),
                      );
                    });
                  },
                ),
              ),
              const SliverPadding(padding: EdgeInsets.only(bottom: 64)),
            ],
          ),
        );
      },
    );
  }

  Widget _filters(BuildContext context) {
    final list =
        c.topState.value.second?.cardData?.areaEntranceV3?.list ??
        const <CardLiveItem>[];
    final index = c.areaIndex.value;
    final sub = c.subAreas.value;
    final busy = c.areaBusy.value;
    final tags = c.newTags;
    final selected = c.tagIndex.value;
    final height = 28 + MediaQuery.textScalerOf(context).scale(16);
    final theme = ColorScheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: height + 10,
          child: Row(
            children: [
              Expanded(
                child: _Strip(
                  count: list.length + 1,
                  builder: (_, i) => _pill(
                    context,
                    i == 0
                        ? context.l10n.homeRecommendations
                        : list[i - 1].title ?? '',
                    i == index,
                    () => c.onSelectArea(i, i == 0 ? null : list[i - 1]),
                  ),
                ),
              ),
              IconButton(
                tooltip: c.showFirstFrame
                    ? context.l10n.homeSwitchToCover
                    : context.l10n.homeSwitchToFirstFrame,
                onPressed: () =>
                    setState(() => c.showFirstFrame = !c.showFirstFrame),
                icon: Icon(
                  c.showFirstFrame
                      ? Icons.photo_outlined
                      : Icons.video_camera_back_outlined,
                  size: 19,
                ),
              ),
              IconButton(
                tooltip: context.l10n.homeGameEvents,
                onPressed: () => Get.toNamed(
                  '/webview',
                  parameters: {
                    'uaType': 'mob',
                    'url':
                        'https://www.bilibili.com/h5/match/data/home?navhide=1&${ThemeUtils.themeUrl(theme.isDark)}',
                  },
                ),
                icon: const Icon(Icons.emoji_events_outlined, size: 19),
              ),
              IconButton(
                tooltip: context.l10n.homeAllLiveCategories,
                onPressed: () => Get.to(const LiveAreaPage()),
                icon: const Icon(Icons.widgets_outlined, size: 19),
              ),
            ],
          ),
        ),
        if (sub.isNotEmpty || (tags?.isNotEmpty ?? false))
          SizedBox(
            height: height,
            child: Row(
              children: [
                if (sub.isNotEmpty)
                  Expanded(
                    child: _Strip(
                      key: ValueKey(c.parentAreaId),
                      count: sub.length + 1,
                      builder: (_, i) {
                        final id = i == 0 ? 0 : int.parse('${sub[i - 1].id}');
                        return _pill(
                          context,
                          i == 0 ? context.l10n.feedAll : sub[i - 1].name!,
                          id == c.areaId,
                          () => c.selectSubArea(id),
                          sub: true,
                        );
                      },
                    ),
                  ),
                if (tags != null && tags.isNotEmpty)
                  glassPopupButton<int>(
                    enabled: !busy,
                    icon: const Icon(Icons.sort, size: 19),
                    onSelected: (i) => c.onSelectTag(i, tags[i].sortType),
                    itemBuilder: (_) => [
                      for (final (i, tag) in tags.indexed)
                        CheckedPopupMenuItem(
                          value: i,
                          checked: i == selected,
                          child: Text(tag.name ?? ''),
                        ),
                    ],
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _pill(
    BuildContext context,
    String title,
    bool active,
    VoidCallback tap, {
    bool sub = false,
  }) {
    final colors = ColorScheme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Material(
          color: active
              ? (sub ? colors.secondaryContainer : colors.onSurface)
              : colors.surfaceContainerHigh.withValues(alpha: sub ? 0 : .6),
          borderRadius: BorderRadius.circular(30),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: tap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: sub ? 12 : 16,
                vertical: 7,
              ),
              child: Text(
                title,
                maxLines: 1,
                style: TextStyle(
                  fontSize: sub ? 13 : 14,
                  color: active
                      ? (sub ? colors.onSecondaryContainer : colors.surface)
                      : colors.onSurface,
                  fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Strip extends StatefulWidget {
  const _Strip({
    super.key,
    required this.count,
    required this.builder,
    this.controller,
  });
  final int count;
  final IndexedWidgetBuilder builder;
  final ScrollController? controller;
  @override
  State<_Strip> createState() => _StripState();
}

class _StripState extends State<_Strip> {
  final _own = ScrollController();
  ScrollController get scroll => widget.controller ?? _own;
  bool hover = false;
  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => hover = true),
    onExit: (_) => setState(() => hover = false),
    child: Stack(
      children: [
        ListView.builder(
          controller: scroll,
          scrollDirection: Axis.horizontal,
          itemCount: widget.count,
          itemBuilder: widget.builder,
        ),
        if (hover)
          ListenableBuilder(
            listenable: scroll,
            builder: (context, _) {
              if (scroll.positions.length != 1 ||
                  !scroll.position.hasContentDimensions) {
                return const SizedBox.shrink();
              }
              final p = scroll.position;
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final sign in [-1, 1])
                    if ((sign < 0 ? p.extentBefore : p.extentAfter) > 1)
                      Center(
                        child: IconButton.filledTonal(
                          visualDensity: VisualDensity.compact,
                          iconSize: 16,
                          onPressed: () => scroll.animateTo(
                            (p.pixels + sign * p.viewportDimension * .75).clamp(
                              0.0,
                              p.maxScrollExtent,
                            ),
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOut,
                          ),
                          icon: Icon(
                            sign < 0 ? Icons.chevron_left : Icons.chevron_right,
                          ),
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                ],
              );
            },
          ),
      ],
    ),
  );
}

class _Follow extends StatelessWidget {
  const _Follow({required this.room});
  final CardLiveItem room;
  @override
  Widget build(BuildContext context) {
    final color = ColorScheme.of(context);
    return Tooltip(
      waitDuration: const Duration(milliseconds: 450),
      decoration: BoxDecoration(
        color: color.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      richMessage: WidgetSpan(
        child: SizedBox(
          width: 210,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if ((room.cover ?? room.systemCover)?.isNotEmpty ?? false)
                NetworkImgLayer(
                  src: room.cover ?? room.systemCover,
                  width: 210,
                  height: 118,
                ),
              Padding(
                padding: const EdgeInsets.all(6),
                child: Text(
                  room.title ?? room.uname ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: color.onSurface, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
      child: SizedBox(
        width: 88,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => PageUtils.toLiveRoom(room.roomid),
          onSecondaryTap: room.uid == null
              ? null
              : () => Get.toNamed('/member?mid=${room.uid}'),
          child: Column(
            spacing: 6,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [color.primary, const Color(0xfffd5269)],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: CircleAvatar(
                    radius: 30,
                    backgroundColor: color.surface,
                    child: NetworkImgLayer(
                      type: .avatar,
                      width: 56,
                      height: 56,
                      src: room.face,
                    ),
                  ),
                ),
              ),
              Text(
                room.uname ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
