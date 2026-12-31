import 'package:yuri/pages/home/widgets/mobile_home_fallback.dart';
import 'package:yuri/pages/hot/mobile_discovery.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/common/widgets/flutter/refresh_indicator.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/common/widgets/video_card/video_card_h.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/model_hot_video_item.dart';
import 'package:yuri/pages/rank/zone/controller.dart';
import 'package:yuri/pages/rank/zone/widget/pgc_rank_item.dart';
import 'package:yuri/utils/grid.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class ZonePage extends StatefulWidget {
  const ZonePage({super.key, this.rid, this.seasonType});

  final int? rid;
  final int? seasonType;

  @override
  State<ZonePage> createState() => _ZonePageState();
}

class _ZonePageState extends State<ZonePage>
    with AutomaticKeepAliveClientMixin, GridMixin {
  late final ZoneController controller;

  @override
  void initState() {
    controller = Get.put(
      ZoneController(rid: widget.rid, seasonType: widget.seasonType),
      tag: '${widget.rid}${widget.seasonType}',
    );
    super.initState();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return refreshIndicator(
      key: controller.refreshKey,
      onRefresh: controller.onRefresh,
      child: CustomScrollView(
        controller: controller.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          ?(widget.rid == 0 ? MobileHomeFallback.sliverOf(context) : null),
          SliverPadding(
            padding: const EdgeInsets.only(top: 7, bottom: 100),
            sliver: Obx(() => _buildBody(controller.loadingState.value)),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(LoadingState<List<dynamic>?> loadingState) {
    return switch (loadingState) {
      Loading() => gridSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? PlatformUtils.isMobile
                  ? _mobileList(response)
                  : SliverGrid.builder(
                      gridDelegate: gridDelegate,
                      itemBuilder: (context, index) {
                        final item = response[index];
                        if (item is HotVideoItemModel) {
                          return VideoCardH(
                            videoItem: item,
                            onRemove: () => controller.loadingState
                              ..value.data!.removeAt(index)
                              ..refresh(),
                          );
                        }
                        return PgcRankItem(item: item);
                      },
                      itemCount: response.length,
                    )
            : HttpError(onReload: controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

  Widget _mobileList(List<dynamic> items) {
    return LibrarySliver(
      layout: LibraryLayout.list,
      itemCount: items.length,
      padding: const EdgeInsetsDirectional.only(start: 8, end: 12),
      itemBuilder: (context, index) {
        final item = items[index];
        final video = item is HotVideoItemModel ? item : null;
        return DiscoveryRank(
          position: video?.rankPosition ?? index + 1,
          child: video == null
              ? PgcRankItem(item: item, mobile: true)
              : VideoCardH(
                  videoItem: video,
                  libraryLayout: LibraryLayout.list,
                  onRemove: () {
                    if (controller.loadingState.value.dataOrNull?.remove(
                          video,
                        ) ==
                        true) {
                      controller.loadingState.refresh();
                    }
                  },
                ),
        );
      },
    );
  }
}
