import 'package:ex_piliplus/models/search/result.dart';
import 'package:ex_piliplus/pages/search_panel/all/controller.dart';
import 'package:ex_piliplus/pages/search_panel/pgc/widgets/item.dart';
import 'package:ex_piliplus/pages/search_panel/view.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ex_piliplus/models/search/search_esports.dart';
import 'package:ex_piliplus/pages/search_panel/all/widgets/activity.dart';
import 'package:ex_piliplus/pages/search_panel/all/widgets/esports.dart';
import 'package:ex_piliplus/pages/search_panel/all/widgets/user.dart';
import 'package:ex_piliplus/pages/search_panel/video/view.dart';

class SearchAllPanel extends SearchVideoPanel {
  const SearchAllPanel({
    super.key,
    required super.keyword,
    required super.tag,
    required super.searchType,
    super.desktop,
  });

  @override
  State<SearchAllPanel> createState() => _SearchAllPanelState();
}

class _SearchAllPanelState
    extends
        CommonSearchPanelState<
          SearchAllPanel,
          SearchVideoData,
          SearchVideoItemModel
        >
    with GridMixin, SearchVideoPanelMixin<SearchAllPanel> {
  @override
  late final SearchAllController controller;

  @override
  void initState() {
    super.initState();
    controller = registerController(
      () => SearchAllController(
        keyword: widget.keyword,
        searchType: widget.searchType,
        tag: widget.tag,
        desktop: widget.desktop,
      ),
    );
  }

  @override
  bool get showEmptyList =>
      (controller.searchEsports?.contest.isNotEmpty == true ||
      controller.searchActivity?.isNotEmpty == true ||
      controller.searchUser?.isNotEmpty == true ||
      controller.searchMedia?.isNotEmpty == true);

  @override
  Widget buildList(List<SearchVideoItemModel> list) {
    if (!widget.desktop) {
      return SliverMainAxisGroup(
        slivers: [
          if (controller.searchEsports case final match?
              when match.contest.isNotEmpty)
            _feature(SearchEsportsItem(item: match)),
          for (final item
              in controller.searchActivity ?? const <SearchActivity>[])
            _feature(SearchActivityItem(item: item, mobile: true)),
          for (final item in controller.searchUser ?? const <SearchUser>[])
            _feature(SearchAllUserItem(item: item, mobile: true)),
          if (controller.searchMedia case final media? when media.isNotEmpty)
            _buildPgc(media),
          if (list.isNotEmpty) super.buildList(list),
        ],
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        if (controller.searchEsports != null) ...[
          _buildEsports(controller.searchEsports!),
          SliverToBoxAdapter(
            child: Divider(
              height: 14,
              color: colorScheme.outline.withValues(alpha: 0.1),
            ),
          ),
        ],
        ...?controller.searchActivity?.map((e) {
          return SliverToBoxAdapter(
            child: SearchActivityItem(item: e),
          );
        }),
        ...?controller.searchUser?.map((e) {
          return SliverToBoxAdapter(
            child: SearchAllUserItem(item: e),
          );
        }),
        if (controller.searchMedia != null) ...[
          _buildPgc(controller.searchMedia!),
          SliverToBoxAdapter(
            child: Divider(
              height: 14,
              color: colorScheme.outline.withValues(alpha: 0.1),
            ),
          ),
        ],
        if (list.isNotEmpty) super.buildList(list),
      ],
    );
  }

  static Widget _buildEsports(SearchEsports item) {
    return SliverToBoxAdapter(child: SearchEsportsItem(item: item));
  }

  static Widget _buildPgc(List<SearchPgcItemModel> list) {
    final Widget child;
    if (list.length == 1) {
      child = SearchPgcItem(item: list.first);
    } else {
      child = ListView.builder(
        padding: .zero,
        itemExtent: 340,
        itemCount: list.length,
        scrollDirection: .horizontal,
        physics: const AlwaysScrollableScrollPhysics(),
        itemBuilder: (context, index) {
          return SearchPgcItem(item: list[index]);
        },
      );
    }
    return SliverToBoxAdapter(child: SizedBox(height: 158, child: child));
  }

  Widget _feature(Widget child) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            colorScheme.primary.withValues(alpha: .035),
            colorScheme.surfaceContainerLow,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: .36),
            width: .6,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: child,
        ),
      ),
    ),
  );
}
