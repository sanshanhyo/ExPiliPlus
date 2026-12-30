import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/common/widgets/flutter/refresh_indicator.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models_new/space/space_cheese/item.dart';
import 'package:yuri/pages/fav/cheese/controller.dart';
import 'package:yuri/pages/member_cheese/widgets/item.dart';
import 'package:yuri/utils/grid.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class FavCheesePage extends StatefulWidget {
  const FavCheesePage({super.key});

  @override
  State<FavCheesePage> createState() => _FavCheesePageState();
}

class _FavCheesePageState extends State<FavCheesePage>
    with AutomaticKeepAliveClientMixin, GridMixin {
  final FavCheeseController _controller = Get.put(FavCheeseController());

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final panel = DesktopSidePanelScope.maybeOf(context);
    final ThemeData theme = Theme.of(context);
    return refreshIndicator(
      onRefresh: _controller.onRefresh,
      child: CustomScrollView(
        controller: _controller.scrollController,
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
              () => _buildBody(theme, _controller.loadingState.value, panel),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    ThemeData theme,
    LoadingState<List<SpaceCheeseItem>?> loadingState,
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
                    _controller.onLoadMore();
                  }
                  final item = response[index];
                  return MemberCheeseItem(
                    item: item,
                    onRemove: () => showConfirmDialog(
                      context: context,
                      title: Text(context.l10n.favoriteRemoveCourseConfirm),
                      onConfirm: () =>
                          _controller.onRemove(index, item.seasonId!),
                    ),
                  );
                },
                itemCount: response.length,
              )
            : HttpError(
                scene: GlassScene.favorite,
                onReload: _controller.onReload,
              ),
      Error(:final errMsg) => HttpError(
        scene: GlassScene.favorite,
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }
}
