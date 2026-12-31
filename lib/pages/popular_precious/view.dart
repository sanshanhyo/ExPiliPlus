import 'package:yuri/pages/common/filtered_page_footer.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/pages/hot/mobile_discovery.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/common/widgets/flutter/refresh_indicator.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/common/widgets/video_card/video_card_h.dart';
import 'package:yuri/common/widgets/view_sliver_safe_area.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/video/source_type.dart';
import 'package:yuri/models/model_hot_video_item.dart';
import 'package:yuri/pages/popular_precious/controller.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/grid.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class PopularPreciousPage extends StatefulWidget {
  const PopularPreciousPage({super.key});

  @override
  State<PopularPreciousPage> createState() => _PopularPreciousPageState();
}

class _PopularPreciousPageState extends State<PopularPreciousPage>
    with GridMixin {
  final _controller = Get.put(PopularPreciousController());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: PlatformUtils.isMobile
          ? LibraryAppBar(title: Text(context.l10n.homeEssentialVideos))
          : AppBar(title: Text(context.l10n.homeEssentialVideos)),
      body: refreshIndicator(
        onRefresh: _controller.onRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            ViewSliverSafeArea(
              sliver: Obx(
                () => filteredPageFooter(
                  _controller,
                  _buildBody(_controller.loadingState.value),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(LoadingState<List<HotVideoItemModel>?> value) {
    switch (value) {
      case Loading():
        return gridSkeleton;
      case Success<List<HotVideoItemModel>?>(:final response):
        if (response == null || response.isEmpty) {
          return HttpError(onReload: _controller.onReload);
        }
        return DiscoveryFeed(
          gridDelegate: gridDelegate,
          itemCount: response.length,
          itemBuilder: (context, index, layout) {
            final item = response[index];
            return VideoCardH(
              videoItem: item,
              libraryLayout: layout,
              onTap: () {
                PageUtils.toVideoPage(
                  bvid: item.bvid,
                  cid: item.cid!,
                  dimension: item.dimension,
                  extraArguments: {
                    'sourceType': SourceType.playlist,
                    'favTitle': context.l10n.homeEssentialVideos,
                    'mediaId': _controller.mediaId,
                    'desc': true,
                    'oid': item.aid,
                    'isContinuePlaying': index != 0,
                  },
                );
              },
            );
          },
        );
      case Error(:final errMsg):
        return HttpError(
          errMsg: errMsg,
          onReload: _controller.onReload,
        );
    }
  }
}
