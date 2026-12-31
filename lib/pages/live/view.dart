import 'package:yuri/pages/common/filtered_page_footer.dart';
import 'package:yuri/pages/home/widgets/mobile_home_fallback.dart';
import 'package:yuri/utils/feed_back.dart';
import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/common/widgets/glass_surface.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/pages/live_search/view.dart';
import 'package:yuri/pages/live/widgets/mobile_live_discovery.dart';
import 'package:yuri/pages/live/desktop_live_home.dart';
import 'package:yuri/common/skeleton/video_card_v.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/flutter/refresh_indicator.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/common/widgets/pair.dart';
import 'package:yuri/common/widgets/sliver/sliver_pinned_header.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models_new/live/live_feed_index/card_list.dart';
import 'package:yuri/pages/live/controller.dart';
import 'package:yuri/pages/live/widgets/live_item_app.dart';
import 'package:yuri/pages/live_area/view.dart';
import 'package:yuri/pages/live_follow/view.dart';
import 'package:yuri/pages/search/widgets/search_text.dart';
import 'package:yuri/utils/extension/theme_ext.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/grid.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/theme_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/sliver_single_child_delegate.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

enum _LiveAction { preview, events, followed }

class LivePage extends StatefulWidget {
  const LivePage({super.key});

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage>
    with AutomaticKeepAliveClientMixin {
  final LiveController controller = Get.put(LiveController());
  late TextScaler textScaler;
  late ColorScheme colorScheme;

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    textScaler = MediaQuery.textScalerOf(context);
    colorScheme = ColorScheme.of(context);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (PlatformUtils.isDesktop) return DesktopLiveHome(controller: controller);
    return Container(
      clipBehavior: Clip.hardEdge,
      margin: const EdgeInsets.symmetric(horizontal: Style.safeSpace),
      decoration: const BoxDecoration(borderRadius: Style.mdRadius),
      child: refreshIndicator(
        key: controller.refreshKey,
        onRefresh: controller.onRefresh,
        child: CustomScrollView(
          controller: controller.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            ?MobileHomeFallback.sliverOf(context),
            Obx(() => _buildFollow(controller.topState.value.first)),
            Obx(() => _buildTop(controller.topState.value)),
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
            Obx(
              () => filteredPageFooter(
                controller,
                _buildBody(controller.loadingState.value),
              ),
            ),
            const SliverPadding(padding: .only(bottom: 100)),
          ],
        ),
      ),
    );
  }

  Widget _buildTop(Pair<LiveCardList?, LiveCardList?> data) {
    final list = data.second?.cardData?.areaEntranceV3?.list;
    if (list == null) return const SliverToBoxAdapter();

    final l = context.l10n;
    return SliverPinnedHeader(
      child: GlassSurface(
        radius: 18,
        level: GlassLevel.heavy,
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 44,
                child: Obx(() {
                  final selected = controller.areaIndex.value;
                  return ListView.builder(
                    primary: false,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    itemCount: list.length + 1,
                    itemBuilder: (context, i) {
                      final item = i == 0 ? null : list[i - 1];
                      final active = i == selected;
                      return Semantics(
                        selected: active,
                        button: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => controller.onSelectArea(i, item),
                          child: Center(
                            child: DecoratedBox(
                              decoration: ShapeDecoration(
                                shape: const StadiumBorder(),
                                color: active
                                    ? colorScheme.primary.withValues(alpha: .14)
                                    : Colors.transparent,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                child: MediaQuery.withClampedTextScaling(
                                  maxScaleFactor: 1.4,
                                  child: Text(
                                    item?.title ?? l.homeRecommendations,
                                    style: TextStyle(
                                      fontSize: 14,
                                      height: 1.15,
                                      fontWeight: active
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: active
                                          ? colorScheme.primary
                                          : colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                }),
              ),
            ),
            IconButton(
              tooltip: l.homeAllLiveCategories,
              icon: const Icon(Icons.grid_view_rounded, size: 20),
              onPressed: () => MobilePageRoute.open<void>(const LiveAreaPage()),
            ),
            IconButton(
              tooltip: l.liveSearchHint,
              icon: const Icon(Icons.search_rounded, size: 21),
              onPressed: () =>
                  MobilePageRoute.open<void>(const LiveSearchPage()),
            ),
            glassPopupButton<_LiveAction>(
              tooltip: l.feedMoreActions,
              icon: const Icon(Icons.more_horiz_rounded, size: 21),
              onSelected: (value) {
                switch (value) {
                  case _LiveAction.preview:
                    setState(
                      () => controller.showFirstFrame =
                          !controller.showFirstFrame,
                    );
                  case _LiveAction.events:
                    Get.toNamed(
                      '/webview',
                      parameters: {
                        'uaType': 'mob',
                        'url':
                            'https://www.bilibili.com/h5/match/data/home?navhide=1&${ThemeUtils.themeUrl(colorScheme.isDark)}',
                      },
                    );
                  case _LiveAction.followed:
                    MobilePageRoute.open<void>(const LiveFollowPage());
                }
              },
              itemBuilder: (_) => [
                for (final (action, icon, title) in [
                  (
                    _LiveAction.followed,
                    Icons.people_outline_rounded,
                    l.homeMyLiveFollowing,
                  ),
                  (
                    _LiveAction.preview,
                    controller.showFirstFrame
                        ? MdiIcons.image
                        : MdiIcons.alphaFBox,
                    controller.showFirstFrame
                        ? l.homeSwitchToCover
                        : l.homeSwitchToFirstFrame,
                  ),
                  (
                    _LiveAction.events,
                    Icons.sports_esports_outlined,
                    l.homeGameEvents,
                  ),
                ])
                  PopupMenuItem(
                    value: action,
                    child: Row(
                      children: [
                        Icon(icon, size: 19),
                        const SizedBox(width: 12),
                        Flexible(child: Text(title)),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  SliverGridDelegateWithExtentAndRatio get gridDelegate =>
      liveRoomGrid(context);

  Widget _buildBody(LoadingState<List?> loadingState) {
    return switch (loadingState) {
      Loading() => SliverPadding(
        padding: const .only(top: Style.cardSpace),
        sliver: SliverGrid(
          gridDelegate: gridDelegate,
          delegate: const SliverSingleChildDelegate(
            child: VideoCardVSkeleton(),
            count: 10,
          ),
        ),
      ),
      Success(:final response) => SliverMainAxisGroup(
        slivers: [
          if (controller.newTags case final newTags? when newTags.isNotEmpty)
            SliverToBoxAdapter(
              child: SizedBox(
                // 8+10+13*textScaler
                height: 22.0 + textScaler.scale(13),
                child: Obx(() {
                  final tagIndex = controller.tagIndex.value;
                  return ListView.separated(
                    scrollDirection: .horizontal,
                    padding: const .only(bottom: 4, top: 4),
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemBuilder: (context, index) {
                      final item = newTags[index];
                      final isCurr = index == tagIndex;
                      return SearchText(
                        height: 1,
                        fontSize: 13,
                        padding: const .symmetric(horizontal: 8, vertical: 5),
                        text: item.name!,
                        bgColor: isCurr
                            ? colorScheme.secondaryContainer
                            : Colors.transparent,
                        textColor: isCurr
                            ? colorScheme.onSecondaryContainer
                            : null,
                        onTap: (value) =>
                            controller.onSelectTag(index, item.sortType),
                      );
                    },
                    itemCount: newTags.length,
                  );
                }),
              ),
            ),
          response != null && response.isNotEmpty
              ? SliverGrid.builder(
                  gridDelegate: gridDelegate,
                  itemBuilder: (context, index) {
                    if (index == response.length - 1) {
                      controller.onLoadMore();
                    }
                    final item = response[index];
                    if (item is LiveCardList) {
                      return LiveCardVApp(
                        item: item.cardData!.smallCardV1!,
                        showFirstFrame: controller.showFirstFrame,
                      );
                    }
                    return LiveCardVApp(
                      item: item,
                      showFirstFrame: controller.showFirstFrame,
                    );
                  },
                  itemCount: response.length,
                )
              : HttpError(onReload: controller.onReload),
        ],
      ),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

  late final _avatarSizeChanges = GStorage.setting.watch(
    key: SettingBoxKey.largeFeedAvatars,
  );

  Widget _buildFollow(LiveCardList? card) {
    final live = card?.cardData?.myIdolV1;
    final items = live?.list;
    if (items == null || items.isEmpty) {
      controller.onTopHeightChanged(0);
      return const SliverToBoxAdapter();
    }
    final count = live?.extraInfo?.totalCount ?? items.length;
    return SliverToBoxAdapter(
      child: StreamBuilder(
        stream: _avatarSizeChanges,
        builder: (context, _) {
          final large = Pref.largeFeedAvatars;
          final height = large ? 62.0 + textScaler.scale(14) : 56.0;
          controller.onTopHeightChanged(height);
          return SizedBox(
            height: height,
            child: Row(
              children: [
                Expanded(
                  child: ListView.builder(
                    controller: controller.followController,
                    scrollDirection: Axis.horizontal,
                    itemExtent: large ? 70 : 49,
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final room = items[index];
                      return InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => PageUtils.toLiveRoom(room.roomid),
                        onLongPress: room.uid == null
                            ? null
                            : () {
                                longPressFeedback(context);
                                Get.toNamed('/member?mid=${room.uid}');
                              },
                        child: Center(
                          child: LiveAvatar(
                            src: room.face,
                            large: large,
                            name: room.uname ?? '',
                          ),
                        ),
                      );
                    },
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      MobilePageRoute.open<void>(const LiveFollowPage()),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Tooltip(
                    message: context.l10n.homeLiveFollowingCount('$count'),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$count',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, size: 19),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
