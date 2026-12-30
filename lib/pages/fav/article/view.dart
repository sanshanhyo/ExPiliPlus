import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/common/widgets/flutter/refresh_indicator.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models_new/fav/fav_article/item.dart';
import 'package:yuri/pages/fav/article/controller.dart';
import 'package:yuri/pages/fav/article/widget/item.dart';
import 'package:yuri/utils/grid.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class FavArticlePage extends StatefulWidget {
  const FavArticlePage({super.key});

  @override
  State<FavArticlePage> createState() => _FavArticlePageState();
}

class _FavArticlePageState extends State<FavArticlePage>
    with AutomaticKeepAliveClientMixin, GridMixin {
  final FavArticleController _favArticleController = Get.put(
    FavArticleController(),
  );

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final panel = DesktopSidePanelScope.maybeOf(context);
    return refreshIndicator(
      onRefresh: _favArticleController.onRefresh,
      child: CustomScrollView(
        controller: _favArticleController.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.only(
              top: 7,
              bottom:
                  MediaQuery.viewPaddingOf(context).bottom +
                  (panel == null ? 100 : 12),
            ),
            sliver: Obx(
              () => _buildBody(_favArticleController.loadingState.value, panel),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    LoadingState<List<FavArticleItemModel>?> loadingState,
    DesktopSidePanelScope? panel,
  ) {
    return switch (loadingState) {
      Loading() =>
        panel == null
            ? gridSkeleton
            : gridSkeletonWith(DesktopSidePanelScope.listGridDelegate),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: panel == null
                    ? gridDelegate
                    : DesktopSidePanelScope.listGridDelegate,
                itemBuilder: (context, index) {
                  if (index == response.length - 1) {
                    _favArticleController.onLoadMore();
                  }
                  final item = response[index];
                  return FavArticleItem(
                    item: item,
                    onDelete: () => showConfirmDialog(
                      context: context,
                      title: Text(context.l10n.favoriteRemoveConfirm),
                      onConfirm: () =>
                          _favArticleController.onRemove(index, item.opusId!),
                    ),
                  );
                },
                itemCount: response.length,
              )
            : HttpError(
                scene: GlassScene.favorite,
                onReload: _favArticleController.onReload,
              ),
      Error(:final errMsg) => HttpError(
        scene: GlassScene.favorite,
        errMsg: errMsg,
        onReload: _favArticleController.onReload,
      ),
    };
  }
}
