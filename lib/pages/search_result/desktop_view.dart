import 'dart:math' as math;

import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/back_detector.dart';
import 'package:yuri/common/widgets/desktop_motion.dart';
import 'package:yuri/models/common/search/search_type.dart';
import 'package:yuri/pages/home/widgets/desktop_search_bar.dart';
import 'package:yuri/pages/main/controller.dart';
import 'package:yuri/pages/main/widgets/desktop_main_sidebar.dart';
import 'package:yuri/pages/main/widgets/desktop_shortcut_help.dart';
import 'package:yuri/pages/search_result/controller.dart';
import 'package:yuri/pages/search_result/panel.dart';
import 'package:yuri/utils/desktop_chrome.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerDeviceKind,
        PointerScrollEvent,
        PointerSignalEvent;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart'
    show WindowCaption, WindowManager;

class DesktopSearchResultPage extends StatefulWidget {
  const DesktopSearchResultPage({
    super.key,
    required this.keyword,
    required this.initialCategory,
    this.initialText,
    this.hintText,
    this.onCategoryChanged,
    this.panelBuilder = buildSearchResultPanel,
  });

  final String keyword;
  final String? initialText;
  final String? hintText;
  final SearchType initialCategory;
  final ValueChanged<SearchType>? onCategoryChanged;
  final SearchResultPanelBuilder panelBuilder;

  @override
  State<DesktopSearchResultPage> createState() =>
      _DesktopSearchResultPageState();
}

class _DesktopSearchResultPageState extends State<DesktopSearchResultPage>
    with SingleTickerProviderStateMixin {
  static const _categories = SearchType.desktopActives;
  static const _historyLimit = 8;

  final _history = <_DesktopSearchQuery>[];
  var _historyIndex = 0;
  _DesktopSearchQuery get _activeQuery => _history[_historyIndex];
  bool get _canGoForward => _historyIndex < _history.length - 1;

  late final TabController _tabs;
  final _tabScroll = TabBarScrollController();
  final _searchFocus = FocusNode();
  late final _searchText = TextEditingController(text: widget.keyword);
  late final _mouseNavigationHandler = _handleMouseNavigation;
  late final MainController? _mainController =
      Get.isRegistered<MainController>() ? Get.find<MainController>() : null;

  @override
  void initState() {
    super.initState();
    _history.add(_DesktopSearchQuery(widget.keyword, widget.initialCategory));
    _tabs = TabController(
      length: _categories.length,
      initialIndex: _categories.indexOf(widget.initialCategory),
      animationDuration: DesktopMotion.enter,
      vsync: this,
    );
    BackDetector.addDesktopRouteHandler(_mouseNavigationHandler);
    if (widget.keyword.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.isCurrentOf(context) != false) _focusSearch();
      });
    }
  }

  @override
  void dispose() {
    BackDetector.removeDesktopRouteHandler(_mouseNavigationHandler);
    _tabs.dispose();
    _tabScroll.dispose();
    _searchText.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _focusSearch() => focusDesktopSearch(_searchFocus, _searchText);

  bool _handleMouseNavigation(bool forward) =>
      mounted &&
      isDesktopShortcutRouteCurrent(context) &&
      _moveInHistory(forward ? 1 : -1);

  void _scrollActiveCategoryToTop() =>
      _activeQuery.controller.toTopIndex.trigger(_activeQuery.category.index);

  void _refreshActiveCategory() =>
      _activeQuery.controller.refreshIndex.trigger(_activeQuery.category.index);

  bool _moveInHistory(int direction) {
    final nextIndex = _historyIndex + direction;
    if (nextIndex < 0 || nextIndex >= _history.length) return false;
    _searchFocus.unfocus();
    setState(() => _historyIndex = nextIndex);
    _tabs.index = _categories.indexOf(_activeQuery.category);
    widget.onCategoryChanged?.call(_activeQuery.category);
    return true;
  }

  void _goBack() {
    if (!_moveInHistory(-1)) Navigator.of(context).maybePop();
  }

  void _selectMainDestination(int index) {
    final main = _mainController!;
    if (main.selectedIndex.value != index) main.setIndex(index);
    Navigator.of(context, rootNavigator: true).popUntil(
      (route) => route.isFirst || route.settings.name == '/',
    );
  }

  void _selectCategory(int index) {
    final query = _activeQuery;
    final category = _categories[index];
    if (query.category == category) {
      _scrollActiveCategoryToTop();
      return;
    }
    setState(() => query.category = category);
    widget.onCategoryChanged?.call(category);
  }

  void _scrollCategories(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        event.kind != PointerDeviceKind.mouse ||
        event.scrollDelta.dx != 0 ||
        event.scrollDelta.dy == 0 ||
        !_tabScroll.hasClients) {
      return;
    }
    final position = _tabScroll.position;
    final delta = position.axisDirection == AxisDirection.left
        ? -event.scrollDelta.dy
        : event.scrollDelta.dy;
    if ((delta > 0 && position.pixels >= position.maxScrollExtent) ||
        (delta < 0 && position.pixels <= position.minScrollExtent)) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (_) => position.pointerScroll(delta),
    );
  }

  Future<void> _submitSearch(String keyword) async {
    if (keyword == _activeQuery.keyword) {
      _refreshActiveCategory();
      return;
    }
    final query = _DesktopSearchQuery(keyword, _activeQuery.category);
    setState(() {
      if (_activeQuery.keyword.isEmpty) {
        _history[_historyIndex] = query;
        return;
      }
      _history.removeRange(_historyIndex + 1, _history.length);
      _history.add(query);
      if (_history.length > _historyLimit) _history.removeAt(0);
      _historyIndex = _history.length - 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rightInset = MediaQuery.viewPaddingOf(context).right;
    final child = Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(right: rightInset),
            child: Row(
              children: [
                if (_mainController case final main?) ...[
                  DesktopMainSidebar(
                    controller: main,
                    highlightCurrentDestination: false,
                    onDestinationSelected: _selectMainDestination,
                    onSearch: _focusSearch,
                  ),
                  VerticalDivider(
                    width: 1,
                    endIndent: MediaQuery.viewPaddingOf(context).bottom,
                    color: theme.colorScheme.outline.withValues(alpha: 0.06),
                  ),
                ],
                Expanded(
                  child: Column(
                    children: [
                      _buildHeader(context),
                      Expanded(
                        child: DesktopContentMotion(
                          revision: (_activeQuery.tag, _activeQuery.category),
                          child: Stack(
                            children: [
                              for (final query in _history.where(
                                (item) => item.keyword.isNotEmpty,
                              ))
                                Positioned.fill(
                                  key: ValueKey(query.tag),
                                  child: Offstage(
                                    offstage: !identical(query, _activeQuery),
                                    child: _DesktopSearchQueryBody(
                                      query: query,
                                      active: identical(query, _activeQuery),
                                      panelBuilder: widget.panelBuilder,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (DesktopChrome.showWindowsCaption)
            Positioned(
              right: 0,
              top: 0,
              width: DesktopChrome.windowsCaptionWidth,
              height: 32,
              child: WindowCaption(
                backgroundColor: theme.colorScheme.surface,
                brightness: theme.brightness,
              ),
            ),
        ],
      ),
    );
    return DesktopShortcutScope(
      page: .searchResults,
      onFocusSearch: _focusSearch,
      onRefresh: _refreshActiveCategory,
      onBackToTop: _scrollActiveCategoryToTop,
      child: child,
    );
  }

  Widget _buildHeader(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final query = _activeQuery;
    final insets = DesktopChrome.headerInsets;
    final extraLeft = _mainController == null && insets.left > 0
        ? DesktopChrome.sideBarWidth
        : 0.0;
    return Container(
      height: DesktopChrome.headerHeight,
      padding: insets.add(EdgeInsets.fromLTRB(8 + extraLeft, 0, 12, 0)),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outline.withValues(alpha: 0.10),
          ),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final searchWidth = math.min(
            width * .48,
            (width * .34).clamp(132.0, 360.0),
          );
          return Row(
            children: [
              _historyButton(
                key: const Key('desktop-search-back'),
                label: l10n.commonBack,
                icon: Icons.chevron_left,
                onPressed: _goBack,
              ),
              if (width >= 264 || _canGoForward)
                _historyButton(
                  key: const Key('desktop-search-forward'),
                  label: l10n.commonNext,
                  icon: Icons.chevron_right,
                  onPressed: _canGoForward ? () => _moveInHistory(1) : null,
                ),
              Expanded(
                child: Listener(
                  onPointerSignal: _scrollCategories,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onPanStart: (_) =>
                        WindowManager.instance.getCurrent()?.startDragging(),
                    child: TabBar(
                      controller: _tabs,
                      scrollController: _tabScroll,
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      splashBorderRadius: Style.mdRadius,
                      dividerColor: Colors.transparent,
                      dividerHeight: 0,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 11),
                      onTap: _selectCategory,
                      tabs: [
                        for (final category in _categories)
                          Obx(
                            () {
                              final label = category.localizedLabel(l10n);
                              final count =
                                  query.controller.count[category.index];
                              return Tab(
                                key: ValueKey(category),
                                height: 44,
                                text: count < 0
                                    ? label
                                    : l10n.searchTabCount(
                                        count > 99 ? '99+' : count,
                                        label,
                                      ),
                              );
                            },
                            key: ValueKey((query.tag, category)),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: searchWidth,
                child: DesktopSearchBar(
                  controller: _searchText,
                  focusNode: _searchFocus,
                  keyword: query.keyword.isEmpty
                      ? widget.initialText ?? ''
                      : query.keyword,
                  hintText: widget.hintText,
                  onSearch: _submitSearch,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _historyButton({
    required Key key,
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
  }) => SizedBox(
    width: 32,
    child: IconButton(
      key: key,
      padding: EdgeInsets.zero,
      tooltip: label,
      onPressed: onPressed,
      icon: Icon(icon),
    ),
  );
}

class _DesktopSearchQuery {
  _DesktopSearchQuery(String keyword, SearchType initialCategory)
    : controller = SearchResultController(keyword: keyword, desktop: true),
      category = initialCategory;

  static int _nextTag = 0;
  final String tag = 'desktop-search-${_nextTag++}';
  final SearchResultController controller;
  SearchType category;
  final storage = PageStorageBucket();
  String get keyword => controller.keyword;
}

class _DesktopSearchQueryBody extends StatefulWidget {
  const _DesktopSearchQueryBody({
    required this.query,
    required this.active,
    required this.panelBuilder,
  });

  final _DesktopSearchQuery query;
  final bool active;
  final SearchResultPanelBuilder panelBuilder;

  @override
  State<_DesktopSearchQueryBody> createState() =>
      _DesktopSearchQueryBodyState();
}

class _DesktopSearchQueryBodyState extends State<_DesktopSearchQueryBody> {
  @override
  void initState() {
    super.initState();
    Get.put<SearchResultController>(
      widget.query.controller,
      tag: widget.query.tag,
    );
  }

  @override
  void dispose() {
    final tag = widget.query.tag;
    if (Get.isRegistered<SearchResultController>(tag: tag)) {
      Get.delete<SearchResultController>(tag: tag);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = widget.query;
    // Preserve per-category data and scroll offsets, not seven complete
    // widget trees for every history entry.
    query.controller.activeCategory = widget.active ? query.category : null;
    return PageStorage(
      bucket: query.storage,
      child: TickerMode(
        enabled: widget.active,
        child: ExcludeFocus(
          excluding: !widget.active,
          child: KeyedSubtree(
            key: ValueKey(query.category),
            child: widget.panelBuilder(
              query.category,
              query.keyword,
              query.tag,
              desktop: true,
            ),
          ),
        ),
      ),
    );
  }
}
