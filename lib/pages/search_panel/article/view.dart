import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/pages/search_panel/mobile_result_items.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:get/get.dart';
import 'package:ex_piliplus/common/widgets/sliver/sliver_floating_header.dart';
import 'package:ex_piliplus/models/search/result.dart';
import 'package:ex_piliplus/pages/search_panel/article/controller.dart';
import 'package:ex_piliplus/pages/search_panel/article/widgets/item.dart';
import 'package:ex_piliplus/pages/search_panel/view.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:material_ui/material_ui.dart';

class SearchArticlePanel extends CommonSearchPanel {
  const SearchArticlePanel({
    super.key,
    required super.keyword,
    required super.tag,
    required super.searchType,
  });

  @override
  State<SearchArticlePanel> createState() => _SearchArticlePanelState();
}

class _SearchArticlePanelState
    extends
        CommonSearchPanelState<
          SearchArticlePanel,
          SearchArticleData,
          SearchArticleItemModel
        >
    with GridMixin {
  @override
  late final SearchArticleController controller;

  @override
  void initState() {
    super.initState();
    controller = registerController(
      () => SearchArticleController(
        keyword: widget.keyword,
        searchType: widget.searchType,
        tag: widget.tag,
      ),
    );
  }

  @override
  Widget buildHeader() {
    if (PlatformUtils.isMobile) {
      return SliverFloatingHeaderWidget(
        backgroundColor: colorScheme.surface,
        child: Obx(
          () => MobileResultFilters(
            order: controller.articleOrderType.value.localizedLabel(
              context.l10n,
            ),
            category: controller.articleZoneType!.value.localizedLabel(
              context.l10n,
            ),
            onTap: () => controller.onShowFilterDialog(context),
          ),
        ),
      );
    }
    return SliverFloatingHeaderWidget(
      backgroundColor: colorScheme.surface,
      child: Padding(
        padding: const .fromLTRB(25, 0, 12, 4),
        child: Row(
          children: [
            Obx(
              () => Text(
                context.l10n.searchSortValue(
                  controller.articleOrderType.value.localizedLabel(
                    context.l10n,
                  ),
                ),
                maxLines: 1,
                style: TextStyle(color: colorScheme.outline),
              ),
            ),
            const Spacer(),
            Obx(
              () => Text(
                context.l10n.searchZoneValue(
                  controller.articleZoneType!.value.localizedLabel(
                    context.l10n,
                  ),
                ),
                maxLines: 1,
                style: TextStyle(color: colorScheme.outline),
              ),
            ),
            const Spacer(),
            SizedBox(
              width: 32,
              height: 32,
              child: IconButton(
                tooltip: context.l10n.searchFilter,
                style: const ButtonStyle(
                  padding: WidgetStatePropertyAll(EdgeInsets.zero),
                ),
                onPressed: () => controller.onShowFilterDialog(context),
                icon: Icon(
                  Icons.filter_list_outlined,
                  size: 18,
                  color: colorScheme.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget buildList(List<SearchArticleItemModel> list) {
    if (PlatformUtils.isMobile) {
      return LibrarySliver(
        layout: LibraryLayout.list,

        itemCount: list.length,
        itemBuilder: (_, index) {
          if (index == list.length - 1) controller.onLoadMore();
          return SearchArticleItem(item: list[index]);
        },
      );
    }
    return SliverGrid.builder(
      gridDelegate: gridDelegate,
      itemBuilder: (context, index) {
        if (index == list.length - 1) {
          controller.onLoadMore();
        }
        return SearchArticleItem(item: list[index]);
      },
      itemCount: list.length,
    );
  }

  @override
  Widget get buildLoading => gridSkeleton;
}
