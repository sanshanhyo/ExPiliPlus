import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/skeleton/video_card_v.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/models/search/result.dart';
import 'package:ex_piliplus/pages/search_panel/controller.dart';
import 'package:ex_piliplus/pages/search_panel/live/widgets/item.dart';
import 'package:ex_piliplus/pages/search_panel/view.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ex_piliplus/common/sliver_single_child_delegate.dart';

class SearchLivePanel extends CommonSearchPanel {
  const SearchLivePanel({
    super.key,
    required super.keyword,
    required super.tag,
    required super.searchType,
  });

  @override
  State<SearchLivePanel> createState() => _SearchLivePanelState();
}

class _SearchLivePanelState
    extends
        CommonSearchPanelState<
          SearchLivePanel,
          SearchLiveData,
          SearchLiveItemModel
        > {
  @override
  late final SearchPanelController<SearchLiveData, SearchLiveItemModel>
  controller;

  @override
  void initState() {
    super.initState();
    controller = registerController(
      () => SearchPanelController<SearchLiveData, SearchLiveItemModel>(
        keyword: widget.keyword,
        searchType: widget.searchType,
        tag: widget.tag,
      ),
    );
  }

  SliverGridDelegateWithExtentAndRatio get gridDelegate =>
      SliverGridDelegateWithExtentAndRatio(
        maxCrossAxisExtent: Grid.smallCardWidth,
        crossAxisSpacing: Style.cardSpace,
        mainAxisSpacing: Style.cardSpace,
        childAspectRatio: Style.aspectRatio,
        mainAxisExtent: PlatformUtils.isMobile
            ? (MediaQuery.textScalerOf(context).scale(14) * 4.15 + 17).clamp(
                80.0,
                double.infinity,
              )
            : MediaQuery.textScalerOf(context).scale(80),
      );

  @override
  Widget buildList(List<SearchLiveItemModel> list) {
    return SliverPadding(
      padding: PlatformUtils.isMobile
          ? const EdgeInsets.fromLTRB(14, 8, 14, 0)
          : const .only(left: Style.safeSpace, right: Style.safeSpace),
      sliver: SliverGrid.builder(
        gridDelegate: gridDelegate,
        itemBuilder: (context, index) {
          if (index == list.length - 1) {
            controller.onLoadMore();
          }
          return LiveItem(liveItem: list[index]);
        },
        itemCount: list.length,
      ),
    );
  }

  @override
  Widget get buildLoading => SliverPadding(
    padding: PlatformUtils.isMobile
        ? const EdgeInsets.fromLTRB(14, 8, 14, 0)
        : const .only(left: Style.safeSpace, right: Style.safeSpace),
    sliver: SliverGrid(
      gridDelegate: gridDelegate,
      delegate: const SliverSingleChildDelegate(
        count: 10,
        child: VideoCardVSkeleton(),
      ),
    ),
  );
}
