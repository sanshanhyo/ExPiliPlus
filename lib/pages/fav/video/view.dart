import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/pages/fav/video/widgets/library_folder.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/fav/fav_folder/list.dart';
import 'package:ex_piliplus/pages/fav/video/controller.dart';
import 'package:ex_piliplus/pages/fav/video/widgets/item.dart';
import 'package:ex_piliplus/pages/fav_detail/view.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class FavVideoPage extends StatefulWidget {
  const FavVideoPage({super.key, this.layout});
  final LibraryLayout? layout;

  @override
  State<FavVideoPage> createState() => _FavVideoPageState();
}

class _FavVideoPageState extends State<FavVideoPage>
    with AutomaticKeepAliveClientMixin, GridMixin {
  final FavController _favController = Get.find<FavController>();

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final panel = DesktopSidePanelScope.maybeOf(context);
    return refreshIndicator(
      onRefresh: _favController.onRefresh,
      child: CustomScrollView(
        controller: _favController.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.only(
              top: 7,
              bottom:
                  (panel == null ? 100 : 12) +
                  MediaQuery.viewPaddingOf(context).bottom,
            ),
            sliver: Obx(
              () => _buildBody(_favController.loadingState.value, panel),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    LoadingState<List<FavFolderInfo>?> loadingState,
    DesktopSidePanelScope? panel,
  ) {
    final text = MediaQuery.textScalerOf(context);
    return switch (loadingState) {
      Loading() =>
        panel == null
            ? gridSkeleton
            : gridSkeletonWith(DesktopSidePanelScope.listGridDelegate),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? widget.layout != null
                  ? LibrarySliver(
                      layout: widget.layout!,
                      gridCaptionExtent: text.scale(15) * 2.8 + 18,
                      itemCount: response.length,
                      itemBuilder: (context, index) {
                        if (index == response.length - 1) {
                          _favController.onLoadMore();
                        }
                        final item = response[index];
                        final tag = 'library-folder-${item.id}-$index';
                        return LibraryFolder(
                          key: ValueKey(tag),
                          item: item,
                          layout: widget.layout!,
                          heroTag: tag,
                          onTap: () => _openFolder(item, tag, panel),
                        );
                      },
                    )
                  : SliverGrid.builder(
                      gridDelegate: panel == null
                          ? gridDelegate
                          : DesktopSidePanelScope.listGridDelegate,
                      itemBuilder: (BuildContext context, int index) {
                        if (index == response.length - 1) {
                          _favController.onLoadMore();
                        }
                        final item = response[index];
                        String heroTag = Utils.makeHeroTag(item.fid);
                        return FavVideoItem(
                          heroTag: heroTag,
                          item: item,
                          onTap: () => _openFolder(item, heroTag, panel),
                          compact: panel != null,
                        );
                      },
                      itemCount: response.length,
                    )
            : HttpError(
                scene: GlassScene.favorite,
                onReload: _favController.onReload,
              ),
      Error(:final errMsg) => HttpError(
        scene: GlassScene.favorite,
        errMsg: errMsg,
        onReload: _favController.onReload,
      ),
    };
  }

  Future<void> _openFolder(
    FavFolderInfo item,
    String heroTag,
    DesktopSidePanelScope? panel,
  ) async {
    final deleted = await (panel == null
        ? Get.toNamed<dynamic>(
            '/favDetail',
            arguments: item,
            parameters: {
              'heroTag': heroTag,
              'mediaId': item.id.toString(),
            },
          )
        : panel.push<bool>(
            (_) => FavDetailPage(mediaId: item.id, heroTag: heroTag),
          ));
    if (deleted == true && mounted) {
      _favController.loadingState.value.dataOrNull?.removeWhere(
        (folder) => folder.id == item.id,
      );
      _favController.loadingState.refresh();
    }
  }
}
