import 'package:ex_piliplus/common/widgets/scroll_physics.dart';
import 'package:ex_piliplus/common/widgets/view_safe_area.dart';
import 'package:ex_piliplus/models/common/search/search_type.dart';
import 'package:ex_piliplus/pages/search/controller.dart';
import 'package:ex_piliplus/pages/search_result/controller.dart';
import 'package:ex_piliplus/pages/search_result/desktop_view.dart';
import 'package:ex_piliplus/pages/search_result/panel.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:get/get.dart';

class SearchResultPage extends StatelessWidget {
  const SearchResultPage({super.key});

  @override
  Widget build(BuildContext context) {
    if (!PlatformUtils.isDesktop) return const _MobileSearchResultPage();

    final arguments = Get.arguments;
    final index = arguments is Map ? arguments['initIndex'] : null;
    const categories = SearchType.actives;
    final initialCategory =
        index is int && index >= 0 && index < categories.length
        ? categories[index]
        : SearchType.all;
    final tag = Get.parameters['tag'];
    final fromSearch = arguments is Map && arguments['fromSearch'] == true;
    return DesktopSearchResultPage(
      keyword: Get.parameters['keyword'] ?? '',
      initialCategory: initialCategory,
      onCategoryChanged: fromSearch
          ? (category) {
              final nextIndex = categories.indexOf(category);
              if (nextIndex >= 0 &&
                  Get.isRegistered<SSearchController>(tag: tag)) {
                Get.find<SSearchController>(tag: tag).initIndex = nextIndex;
              }
            }
          : null,
    );
  }
}

class _MobileSearchResultPage extends StatefulWidget {
  const _MobileSearchResultPage();

  @override
  State<_MobileSearchResultPage> createState() =>
      _MobileSearchResultPageState();
}

class _MobileSearchResultPageState extends State<_MobileSearchResultPage>
    with SingleTickerProviderStateMixin {
  late SearchResultController _searchResultController;
  late TabController _tabController;
  final String _tag = DateTime.now().millisecondsSinceEpoch.toString();
  final bool _isFromSearch = Get.arguments?['fromSearch'] ?? false;
  SSearchController? sSearchController;

  @override
  void initState() {
    super.initState();
    _searchResultController = Get.put(
      SearchResultController(),
      tag: _tag,
    );

    _tabController = TabController(
      vsync: this,
      initialIndex: Get.arguments?['initIndex'] ?? 0,
      length: SearchType.actives.length,
    );

    if (_isFromSearch) {
      try {
        sSearchController = Get.find<SSearchController>(
          tag: Get.parameters['tag'],
        );
        _tabController.addListener(listener);
      } catch (_) {}
    }
  }

  void listener() {
    sSearchController?.initIndex = _tabController.index;
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(listener)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        shape: Border(
          bottom: BorderSide(
            color: theme.dividerColor.withValues(alpha: 0.08),
            width: 1,
          ),
        ),
        title: GestureDetector(
          onTap: () {
            if (_isFromSearch) {
              Get.back(result: true);
            } else {
              Get.offNamed(
                '/search',
                parameters: {'text': _searchResultController.keyword},
              );
            }
          },
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: double.infinity,
            child: Text(
              _searchResultController.keyword,
              style: theme.textTheme.titleMedium,
              maxLines: 1,
            ),
          ),
        ),
      ),
      body: ViewSafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TabBar(
              overlayColor: const WidgetStatePropertyAll(Colors.transparent),
              splashFactory: NoSplash.splashFactory,
              padding: const EdgeInsets.only(top: 4, left: 8, right: 8),
              controller: _tabController,
              tabs: SearchType.actives
                  .map(
                    (item) => Obx(
                      () {
                        int count = _searchResultController.count[item.index];
                        return Tab(
                          text:
                              '${item.localizedLabel(context.l10n)}${count != -1 ? ' ${count > 99 ? '99+' : count}' : ''}',
                        );
                      },
                    ),
                  )
                  .toList(),
              isScrollable: true,
              indicatorWeight: 0,
              indicatorPadding: const EdgeInsets.symmetric(
                horizontal: 3,
                vertical: 8,
              ),
              indicator: BoxDecoration(
                color: theme.colorScheme.secondaryContainer,
                borderRadius: const BorderRadius.all(Radius.circular(20)),
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              labelColor: theme.colorScheme.onSecondaryContainer,
              labelStyle:
                  TabBarTheme.of(
                    context,
                  ).labelStyle?.copyWith(fontSize: 13) ??
                  const TextStyle(fontSize: 13),
              dividerColor: Colors.transparent,
              dividerHeight: 0,
              unselectedLabelColor: theme.colorScheme.outline,
              tabAlignment: TabAlignment.start,
              onTap: (index) {
                if (!_tabController.indexIsChanging) {
                  if (_searchResultController.toTopIndex.value == index) {
                    _searchResultController.toTopIndex.refresh();
                  } else {
                    _searchResultController.toTopIndex.value = index;
                  }
                }
              },
            ),
            Expanded(
              child: tabBarView(
                controller: _tabController,
                children: SearchType.actives
                    .map(
                      (item) => buildSearchResultPanel(
                        item,
                        _searchResultController.keyword,
                        _tag,
                        desktop: false,
                      ),
                    )
                    .toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
