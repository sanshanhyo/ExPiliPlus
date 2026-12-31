import 'package:yuri/pages/common/filtered_page_footer.dart';
import 'package:yuri/pages/home/widgets/mobile_home_fallback.dart';
import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/pages/hot/mobile_discovery.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/common/widgets/flutter/refresh_indicator.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/common/widgets/video_card/video_card_h.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/home_tab_type.dart';
import 'package:yuri/models/model_hot_video_item.dart';
import 'package:yuri/pages/home/controller.dart';
import 'package:yuri/pages/hot/controller.dart';
import 'package:yuri/pages/rank/view.dart';
import 'package:yuri/utils/grid.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class HotPage extends StatefulWidget {
  const HotPage({super.key, this.standalone = false});

  final bool standalone;

  @override
  State<HotPage> createState() => _HotPageState();
}

class _HotPageState extends State<HotPage>
    with AutomaticKeepAliveClientMixin, GridMixin {
  late final HotController controller = Get.put(
    HotController(),
    tag: widget.standalone ? 'hot-${identityHashCode(this)}' : null,
  );

  @override
  bool get wantKeepAlive => true;

  Widget _buildEntranceItem({
    required String iconUrl,
    required String title,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        spacing: 4,
        mainAxisSize: MainAxisSize.min,
        children: [
          NetworkImgLayer(
            width: 35,
            height: 35,
            type: .emote,
            src: iconUrl,
          ),
          Text(
            title,
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
    );
  }

  void _openRank() {
    if (!widget.standalone && Get.isRegistered<HomeController>()) {
      final home = Get.find<HomeController>();
      final index = home.tabs.indexOf(HomeTabType.rank);
      if (index >= 0) {
        home.tabController.animateTo(index);
        return;
      }
    }
    MobilePageRoute.open<void>(RankPage.standalone(context.l10n.homeRankings));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (!widget.standalone) return _feed();
    final panel = DesktopSidePanelScope.maybeOf(context);
    return Scaffold(
      appBar: AppBar(
        title: DesktopPanelTitle(
          '/hot',
          child: Text(context.l10n.navigationTrending),
        ),
        automaticallyImplyLeading: panel == null,
        actions: [if (panel != null) panel.leading(context)],
      ),
      body: _feed(),
    );
  }

  Widget _feed() {
    return refreshIndicator(
      key: controller.refreshKey,
      onRefresh: controller.onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        controller: controller.scrollController,
        slivers: [
          ?MobileHomeFallback.sliverOf(context),
          if (Pref.showHotRcmd && PlatformUtils.isMobile)
            SliverToBoxAdapter(
              child: DiscoveryShortcuts(
                openRank: _openRank,
                openWeekly: () => Get.toNamed('/popularSeries'),
                openEssentials: () => Get.toNamed('/popularPrecious'),
              ),
            )
          else if (Pref.showHotRcmd)
            SliverToBoxAdapter(
              child: Padding(
                padding: const .only(left: 12, top: 12, right: 12),
                child: Row(
                  mainAxisAlignment: .spaceEvenly,
                  children: [
                    _buildEntranceItem(
                      iconUrl: 'https://i0.hdslb.com/bfs/archive/a3f11218aaf4521b4967db2ae164ecd3052586b9.png',
                      title: context.l10n.homeRankings,
                      onTap: _openRank,
                    ),
                    _buildEntranceItem(
                      iconUrl: 'https://i0.hdslb.com/bfs/archive/552ebe8c4794aeef30ebd1568b59ad35f15e21ad.png',
                      title: context.l10n.homeWeeklyMustWatch,
                      onTap: () => Get.toNamed('/popularSeries'),
                    ),
                    _buildEntranceItem(
                      iconUrl: 'https://i0.hdslb.com/bfs/archive/3693ec9335b78ca57353ac0734f36a46f3d179a9.png',
                      title: context.l10n.homeEssentialVideos,
                      onTap: () => Get.toNamed('/popularPrecious'),
                    ),
                  ],
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.only(top: 7, bottom: 100),
            sliver: Obx(
              () => filteredPageFooter(
                controller,
                _buildBody(controller.loadingState.value),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(LoadingState<List<HotVideoItemModel>?> loadingState) {
    return switch (loadingState) {
      Loading() => gridSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? _videos(response)
            : HttpError(onReload: controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

  Widget _videos(List<HotVideoItemModel> videos) {
    return DiscoveryFeed(
      gridDelegate: gridDelegate,
      itemCount: videos.length,
      itemBuilder: (context, index, layout) {
        if (index == videos.length - 1) controller.onLoadMore();
        final item = videos[index];
        return VideoCardH(
          videoItem: item,
          libraryLayout: layout,
          onRemove: () {
            if (controller.loadingState.value.dataOrNull?.remove(item) ==
                true) {
              controller.loadingState.refresh();
            }
          },
        );
      },
    );
  }
}
