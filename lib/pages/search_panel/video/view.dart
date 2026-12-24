import 'package:ex_piliplus/common/widgets/sliver/sliver_floating_header.dart';
import 'package:ex_piliplus/pages/search_panel/video/mobile_results.dart';
import 'package:ex_piliplus/models/common/search/video_search_type.dart';
import 'package:ex_piliplus/models/search/result.dart';
import 'package:ex_piliplus/pages/search_panel/video/controller.dart';
import 'package:ex_piliplus/pages/search_panel/video/desktop_results.dart';
import 'package:ex_piliplus/pages/search_panel/video/desktop_toolbar.dart';
import 'package:ex_piliplus/pages/search_panel/view.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class SearchVideoPanel extends CommonSearchPanel {
  const SearchVideoPanel({
    super.key,
    required super.keyword,
    required super.tag,
    required super.searchType,
    this.desktop = false,
  });

  final bool desktop;

  @override
  State<SearchVideoPanel> createState() => _SearchVideoPanelState();
}

class _SearchVideoPanelState
    extends
        CommonSearchPanelState<
          SearchVideoPanel,
          SearchVideoData,
          SearchVideoItemModel
        >
    with GridMixin, SearchVideoPanelMixin<SearchVideoPanel> {
  @override
  late final SearchVideoController controller;

  @override
  void initState() {
    super.initState();
    controller = registerController(
      () => SearchVideoController(
        keyword: widget.keyword,
        searchType: widget.searchType,
        tag: widget.tag,
        desktop: widget.desktop,
      ),
    );
  }
}

mixin SearchVideoPanelMixin<S extends SearchVideoPanel>
    on
        CommonSearchPanelState<S, SearchVideoData, SearchVideoItemModel>,
        GridMixin {
  @override
  SearchVideoController get controller;

  @override
  Widget buildHeader() {
    if (widget.desktop) {
      return PinnedHeaderSliver(
        child: DesktopSearchToolbar(controller: controller),
      );
    }
    return SliverFloatingHeaderWidget(
      backgroundColor: colorScheme.surface,
      child: Obx(
        () => MobileVideoOrderBar(
          selected: controller.selectedType.value,
          onChanged: (order) => controller
            ..order = order == ArchiveFilterType.totalrank ? '' : order.name
            ..selectedType.value = order
            ..onSortSearch(getBack: false),
        ),
      ),
    );
  }

  @override
  Widget buildList(List<SearchVideoItemModel> list) {
    if (widget.desktop) {
      return DesktopSearchVideoResults(
        items: list,
        onLoadMore: controller.onLoadMore,
        onRemove: (video) => controller.loadingState
          ..value.dataOrNull?.remove(video)
          ..refresh(),
      );
    }
    return MobileVideoResults(
      items: list,
      onLoadMore: controller.onLoadMore,
      onRemove: (video) {
        final results = controller.loadingState;
        if (results.value.dataOrNull?.remove(video) == true) results.refresh();
      },
    );
  }

  @override
  Widget get buildLoading =>
      widget.desktop ? const DesktopSearchVideoResults() : gridSkeleton;
}
