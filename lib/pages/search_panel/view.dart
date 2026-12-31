import 'package:yuri/pages/common/filtered_page_footer.dart';
import 'package:yuri/common/widgets/flutter/refresh_indicator.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/search/search_type.dart';
import 'package:yuri/models/search/result.dart';
import 'package:yuri/pages/search_panel/controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

abstract class CommonSearchPanel extends StatefulWidget {
  const CommonSearchPanel({
    super.key,
    required this.keyword,
    required this.searchType,
    required this.tag,
  });

  final String keyword;
  final SearchType searchType;
  final String tag;
}

abstract class CommonSearchPanelState<
  S extends CommonSearchPanel,
  R extends SearchNumData<T>,
  T
>
    extends State<S>
    with AutomaticKeepAliveClientMixin {
  SearchPanelController<R, T> get controller;

  late ColorScheme colorScheme;
  bool _desktop = false;

  C registerController<C extends SearchPanelController<R, T>>(
    C Function() create,
  ) {
    final tag = widget.searchType.name + widget.tag;
    final registered = Get.isRegistered<C>(tag: tag)
        ? Get.find<C>(tag: tag)
        : Get.put<C>(create(), tag: tag);
    if (registered.searchResultController != null) {
      _desktop = registered.searchResultController!.desktop;
      registered.searchResultController!.retainPanel(widget.searchType, () {
        if (Get.isRegistered<C>(tag: tag)) Get.delete<C>(tag: tag);
      });
    }
    return registered;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = ColorScheme.of(context);
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    if (!_desktop) controller.cancelListener();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    // Inactive queries keep only their lightweight shell, never layout
    // a hidden grid or start pages when the window is resized.
    if (_desktop && !TickerMode.valuesOf(context).enabled) {
      return const SizedBox.shrink();
    }
    return refreshIndicator(
      onRefresh: controller.onRefresh,
      child: CustomScrollView(
        key: _desktop ? PageStorageKey(widget.searchType) : null,
        controller: controller.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          ?buildHeader(),
          SliverPadding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
            ),
            sliver: Obx(
              () => filteredPageFooter(
                controller,
                _buildBody(controller.loadingState.value),
                keepHeader: showEmptyList,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget get buildLoading;
  bool get showEmptyList => false;

  Widget _buildBody(LoadingState<List<T>?> loadingState) {
    return switch (loadingState) {
      Loading() => buildLoading,
      Success(:final response) =>
        response?.isNotEmpty == true || showEmptyList
            ? buildList(response ?? const [])
            : HttpError(
                scene: GlassScene.search,
                onReload: controller.onReload,
              ),
      Error(:final errMsg) => HttpError(
        scene: GlassScene.search,
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

  Widget? buildHeader() => null;

  Widget buildList(List<T> list);
}
