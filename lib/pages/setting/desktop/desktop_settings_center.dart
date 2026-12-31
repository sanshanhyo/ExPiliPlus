import 'package:yuri/common/widgets/button/desktop_back_button.dart';
import 'package:yuri/common/widgets/glass_routes.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:yuri/common/widgets/desktop_motion.dart';
import 'package:yuri/pages/main/widgets/desktop_shortcut_help.dart';
import 'package:yuri/models/common/desktop_sidebar_shortcut.dart';
import 'package:yuri/pages/studio/studio_editor.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/pages/setting/desktop/desktop_setting_content.dart';
import 'package:yuri/pages/setting/desktop/desktop_settings_catalog.dart';
import 'package:yuri/pages/setting/desktop/desktop_settings_navigator.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:get/get.dart'
    show GetObserver, GetPageRoute, PageRouteReportMixin;
import 'package:material_ui/material_ui.dart';

/// The two legacy settings routes share one desktop window.
class DesktopSettingsRoute extends PopupRoute<dynamic>
    with PageRouteReportMixin<dynamic> {
  DesktopSettingsRoute({
    required RouteSettings settings,
    this.catalogBuilder,
    this.initialDetail,
  }) : super(
         settings: settings,
         traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
       );

  // Default categories for deep links that bypass the settings list.
  static const detailCategories = <String, DesktopSettingsCategoryId>{
    '/colorSetting': .appearance,
    '/fontSizeSetting': .appearance,
    '/barSetting': .appearance,
    '/playSpeedSet': .playback,
    '/blackListPage': .account,
    '/syncPlay': .enhancements,
    '/sponsorBlock': .enhancements,
    '/smartSkip': .enhancements,
  };

  final WidgetBuilder? initialDetail;

  static bool matches(String? name) => switch (_uri(name)?.path) {
    '/setting' || '/settingsSearch' => true,
    _ => false,
  };

  static Uri? _uri(String? name) => name == null ? null : Uri.tryParse(name);

  final DesktopSettingsCatalog Function(BuildContext)? catalogBuilder;
  final _window = GlobalKey<_DesktopSettingsWindowState>();
  bool _closing = false;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => switch (navigator?.context) {
    final context? => MaterialLocalizations.of(
      context,
    ).modalBarrierDismissLabel,
    null => null,
  };

  @override
  Color get barrierColor =>
      (navigator == null
              ? Colors.black
              : Theme.of(navigator!.context).colorScheme.scrim)
          .withValues(alpha: .32);

  @override
  Curve get barrierCurve => DesktopMotion.curve;

  @override
  Duration get transitionDuration => switch (navigator?.context) {
    final context? => DesktopMotion.durationOf(context),
    null => DesktopMotion.enter,
  };

  @override
  Duration get reverseTransitionDuration => switch (navigator?.context) {
    final context? => DesktopMotion.durationOf(context, DesktopMotion.exit),
    null => DesktopMotion.exit,
  };

  void _dismiss() {
    if (_closing || !isCurrent) return;
    _closing = true;
    navigator?.pop();
  }

  @override
  bool didPop(dynamic result) {
    if (!_closing && _window.currentState?._handleBack(result) == true) {
      return false;
    }
    return super.didPop(result);
  }

  @override
  Widget buildModalBarrier() => AnimatedModalBarrier(
    dismissible: true,
    onDismiss: _dismiss,
    semanticsLabel: barrierLabel,
    color: ColorTween(begin: Colors.transparent, end: barrierColor).animate(
      animation!.drive(CurveTween(curve: barrierCurve)),
    ),
  );

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final target = _uri(settings.name);
    final requestedCategory =
        detailCategories[target?.path]?.name ??
        target?.queryParameters['category'];
    return SafeArea(
      minimum: const EdgeInsets.all(14),
      child: Center(
        child: LayoutBuilder(
          builder: (context, constraints) => DesktopMotion.transition(
            context,
            animation,
            SizedBox(
              width: math.min(1080, constraints.maxWidth),
              height: math.min(
                constraints.maxHeight,
                constraints.maxHeight * .87 + 12,
              ),
              child: _DesktopSettingsWindow(
                key: _window,
                catalogBuilder: catalogBuilder,
                initialCategory: requestedCategory,
                initialDetail: initialDetail,
                autofocusSearch: target?.path == '/settingsSearch',
                onClose: _dismiss,
              ),
            ),
            scale: 1,
          ),
        ),
      ),
    );
  }
}

class _DesktopSettingsWindow extends StatefulWidget {
  const _DesktopSettingsWindow({
    super.key,
    required this.catalogBuilder,
    required this.initialCategory,
    required this.initialDetail,
    required this.autofocusSearch,
    required this.onClose,
  });

  final DesktopSettingsCatalog Function(BuildContext)? catalogBuilder;
  final String? initialCategory;
  final WidgetBuilder? initialDetail;
  final bool autofocusSearch;
  final VoidCallback onClose;

  @override
  State<_DesktopSettingsWindow> createState() => _DesktopSettingsWindowState();
}

class _DesktopSettingsWindowState extends State<_DesktopSettingsWindow> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode(debugLabel: 'Settings search');
  final _navigator = GlobalKey<NavigatorState>();
  final _pageStorage = PageStorageBucket();
  final _categoryScroll = ScrollController();
  final _categoryKeys = <DesktopSettingsCategoryId, GlobalKey>{};
  final _rowKeys = <(DesktopSettingsCategoryId, String), GlobalKey>{};
  final _storageSubscriptions = <StreamSubscription<dynamic>>[];
  late final _navigation = _SettingsNavigatorObserver(_didChangeDetails);
  DesktopSettingsCatalog? _catalog;
  late DesktopSettingsCategoryId _selectedCategory;
  String _query = '';
  String? _revealedEntryId;
  int _revealRevision = 0;

  @override
  void initState() {
    super.initState();
    final useAppCatalog = widget.catalogBuilder == null;
    final stored = useAppCatalog
        ? GStorage.localCache.get(LocalCacheKey.desktopLastSettingsCategory)
        : null;
    _selectedCategory =
        _categoryId(widget.initialCategory) ??
        _categoryId(stored) ??
        DesktopSettingsCategoryId.general;
    if (useAppCatalog) {
      _storageSubscriptions.addAll([
        Accounts.account.watch().listen((_) => _invalidateCatalog()),
        GStorage.setting.watch().listen((_) => _invalidateCatalog()),
        GStorage.video.watch().listen((_) => _invalidateCatalog()),
        GStorage.localCache.watch().listen((event) {
          if (event.key != LocalCacheKey.desktopLastSettingsCategory) {
            _invalidateCatalog();
          }
        }),
      ]);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollCategoryIntoView();
      if (widget.autofocusSearch) _searchFocus.requestFocus();
    });
  }

  static DesktopSettingsCategoryId? _categoryId(Object? name) {
    for (final id in DesktopSettingsCategoryId.values) {
      if (id.name == name) return id;
    }
    return null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _catalog = null;
  }

  @override
  void dispose() {
    for (final subscription in _storageSubscriptions) {
      unawaited(subscription.cancel());
    }
    _search.dispose();
    _searchFocus.dispose();
    _categoryScroll.dispose();
    super.dispose();
  }

  void _invalidateCatalog() {
    if (mounted) setState(() => _catalog = null);
  }

  void _didChangeDetails() {
    // A nested Navigator can report its first route during the outer build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  bool _handleBack(dynamic result) {
    final nested = _navigator.currentState;
    if (nested?.canPop() == true) {
      unawaited(nested!.maybePop(result));
      return true;
    }
    if (isComposingDesktopText) return true;
    if (_query.isNotEmpty) {
      _clearSearch();
      _searchFocus.unfocus();
      return true;
    }
    if (!_searchFocus.hasFocus) return false;
    _searchFocus.unfocus();
    return true;
  }

  Future<T?> _openPage<T>(
    String title,
    WidgetBuilder builder, {
    required bool hasOwnTitle,
  }) async {
    final nested = _navigator.currentState;
    if (!mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        nested == null) {
      return null;
    }
    _searchFocus.unfocus();
    return nested.push<T>(
      _SettingsDetailRoute<T>(
        title: title,
        hasOwnTitle: hasOwnTitle,
        reducedMotion: DesktopMotion.reduced(context),
        builder: builder,
      ),
    );
  }

  void _replaceWindow(String name) {
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) return;
    final navigator = route.navigator!;
    _searchFocus.unfocus();
    // Do not pop the nested editor or let a search query intercept Back.
    // Removing the outer popup before the next push also prevents the old
    // settings surface from showing through the guide during its entrance.
    navigator.removeRoute(route);
    unawaited(navigator.pushNamed<void>(name));
  }

  void _focusSearch() {
    _navigator.currentState?.popUntil((route) => route.isFirst);
    focusDesktopSearch(_searchFocus, _search);
  }

  void _changeSearch(String value) {
    final query = value.trim();
    if (query == _query) return;
    _navigator.currentState?.popUntil((route) => route.isFirst);
    setState(() => _query = query);
  }

  void _clearSearch() {
    _search.clear();
    if (_query.isNotEmpty) setState(() => _query = '');
  }

  void _select(DesktopSettingsCategoryId id) {
    _navigator.currentState?.popUntil((route) => route.isFirst);
    _searchFocus.unfocus();
    _search.clear();
    setState(() {
      _query = '';
      _selectedCategory = id;
      _revealedEntryId = null;
    });
    if (widget.catalogBuilder == null) {
      unawaited(
        GStorage.localCache.put(
          LocalCacheKey.desktopLastSettingsCategory,
          id.name,
        ),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollCategoryIntoView();
    });
  }

  GlobalKey _rowKey(DesktopSettingsCategoryId category, String entry) =>
      _rowKeys.putIfAbsent((category, entry), GlobalKey.new);

  void _reveal(DesktopSettingsMatch match) {
    final id = match.category.id;
    _select(id);
    setState(() {
      _revealedEntryId = match.entry.id;
      _revealRevision++;
    });
    final revision = _revealRevision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          revision != _revealRevision ||
          _selectedCategory != id ||
          _query.isNotEmpty) {
        return;
      }
      if (_rowKey(id, match.entry.id).currentContext case final target?) {
        unawaited(
          Scrollable.ensureVisible(
            target,
            alignment: .18,
            duration: DesktopMotion.durationOf(target),
            curve: DesktopMotion.curve,
          ),
        );
      }
    });
  }

  void _scrollCategoryIntoView() {
    if (_categoryKeys[_selectedCategory]?.currentContext case final target?) {
      unawaited(
        Scrollable.ensureVisible(
          target,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final catalog = _catalog ??=
        (widget.catalogBuilder ?? DesktopSettingsCatalog.of)(context);
    final category = catalog.categories.firstWhere(
      (category) => category.id == _selectedCategory,
      orElse: () => catalog.categories.first,
    );
    final searching = _query.isNotEmpty;
    final detail = _navigation.detail;
    final title = _navigation.canGoBack
        ? detail == null || detail.hasOwnTitle
              ? category.title
              : detail.title
        : searching
        ? l10n.desktopSettingsSearchResults
        : category.title;
    return DesktopShortcutScope(
      page: .settings,
      onFocusSearch: _focusSearch,
      child: DesktopSettingsNavigator(
        openPage: _openPage,
        replaceWindow: _replaceWindow,
        child: Semantics(
          namesRoute: true,
          scopesRoute: true,
          explicitChildNodes: true,
          label: l10n.settingsTitle,
          child: Material(
            key: const ValueKey('desktop-settings-window'),
            elevation: 16,
            color: scheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: scheme.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 675;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!compact)
                      SizedBox(
                        width: constraints.maxWidth < 830 ? 202 : 226,
                        child: _categoryRail(category, catalog),
                      ),
                    if (!compact) const VerticalDivider(width: 1, thickness: 1),
                    Expanded(
                      key: const ValueKey('desktop-settings-main'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _header(
                            title,
                            canGoBack: _navigation.canGoBack || searching,
                          ),
                          if (compact) _compactTools(category, catalog),
                          const Divider(height: 1, thickness: 1),
                          Expanded(
                            child: _SettingsPaneScope(
                              selected: category,
                              catalog: catalog,
                              query: _query,
                              child: _buildPaneNavigator(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField() => TextField(
    key: const ValueKey('desktop-settings-search'),
    controller: _search,
    focusNode: _searchFocus,
    onChanged: _changeSearch,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: context.l10n.desktopSettingsSearchHint,
      isDense: true,
      prefixIcon: const Icon(Icons.search, size: 18),
      prefixIconConstraints: const BoxConstraints(minWidth: 35),
      suffixIcon: _query.isEmpty
          ? null
          : IconButton(
              tooltip: context.l10n.commonClear,
              iconSize: 16,
              onPressed: _clearSearch,
              icon: const Icon(Icons.close),
            ),
      suffixIconConstraints: const BoxConstraints.tightFor(
        width: 36,
        height: 36,
      ),
      contentPadding: const EdgeInsetsDirectional.fromSTEB(0, 10, 8, 10),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Theme.of(context).colorScheme.primary),
      ),
    ),
    style: Theme.of(context).textTheme.bodyMedium,
  );

  Widget _categoryRail(
    DesktopSettingsCategory active,
    DesktopSettingsCatalog catalog,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ColoredBox(
      color: colors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 15, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(5, 0, 5, 11),
              child: Text(
                context.l10n.settingsTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _buildSearchField(),
            const SizedBox(height: 11),
            Expanded(
              child: Scrollbar(
                controller: _categoryScroll,
                child: SingleChildScrollView(
                  controller: _categoryScroll,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final group in DesktopSettingsGroup.values)
                        if (catalog.categories.any(
                          (item) => item.group == group,
                        )) ...[
                          Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                              8,
                              12,
                              4,
                              5,
                            ),
                            child: Text(
                              group.title(context),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          for (final category in catalog.categories.where(
                            (item) => item.group == group,
                          )) ...[
                            _categoryButton(
                              anchor: _categoryKeys.putIfAbsent(
                                category.id,
                                GlobalKey.new,
                              ),
                              id: category.id.name,
                              icon: category.icon,
                              title: category.title,
                              onTap: () => _select(category.id),
                              selected:
                                  _query.isEmpty && category.id == active.id,
                            ),
                            if (category.id == .enhancements)
                              _categoryButton(
                                id: 'layout',
                                icon: StudioButton.icon,
                                title: StudioButton.title,
                                onTap: _openLayout,
                                selected: false,
                              ),
                          ],
                        ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openLayout([StudioArea area = StudioArea.home]) {
    _searchFocus.unfocus();
    unawaited(StudioButton.open(context, initialArea: area));
  }

  Widget _categoryButton({
    GlobalKey? anchor,
    required String id,
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    required bool selected,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      key: anchor,
      padding: const EdgeInsets.only(bottom: 2),
      child: Semantics(
        selected: selected,
        child: Material(
          color: selected ? colors.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            key: ValueKey('settings-category-$id'),
            borderRadius: BorderRadius.circular(9),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
              child: Row(
                spacing: 9,
                children: [
                  Icon(
                    icon,
                    size: 19,
                    color: selected
                        ? colors.onPrimaryContainer
                        : colors.onSurfaceVariant,
                  ),
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: selected
                            ? colors.onPrimaryContainer
                            : colors.onSurface,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _compactTools(
    DesktopSettingsCategory active,
    DesktopSettingsCatalog catalog,
  ) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(10, 0, 12, 10),
    child: Row(
      spacing: 9,
      children: [
        glassPopupButton<DesktopSettingsCategoryId>(
          key: const ValueKey('desktop-settings-categories'),
          initialValue: active.id,
          tooltip: context.l10n.desktopSettingsCategories,
          icon: const Icon(Icons.menu),
          onSelected: _select,
          itemBuilder: (context) => [
            for (final category in catalog.categories) ...[
              PopupMenuItem(
                value: category.id,
                child: Row(
                  spacing: 10,
                  children: [
                    Icon(category.icon, size: 18),
                    Expanded(child: Text(category.title)),
                  ],
                ),
              ),
              if (category.id == .enhancements)
                PopupMenuItem(
                  key: const ValueKey('settings-category-layout'),
                  onTap: _openLayout,
                  child: const Row(
                    spacing: 10,
                    children: [
                      Icon(StudioButton.icon, size: 18),
                      Expanded(child: Text(StudioButton.title)),
                    ],
                  ),
                ),
            ],
          ],
        ),
        Expanded(child: _buildSearchField()),
      ],
    ),
  );

  Widget _header(String title, {required bool canGoBack}) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 10, 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      spacing: 6,
      children: [
        if (canGoBack)
          DesktopBackButton(
            key: const ValueKey('desktop-settings-back'),
            onPressed: () => _handleBack(null),
          ),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        IconButton(
          key: const ValueKey('desktop-settings-close'),
          tooltip: context.l10n.commonClose,
          onPressed: widget.onClose,
          icon: const Icon(Icons.close, size: 21),
        ),
      ],
    ),
  );

  Widget _buildPaneNavigator() => LayoutBuilder(
    builder: (context, constraints) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        size: constraints.biggest,
        padding: EdgeInsets.zero,
        viewPadding: EdgeInsets.zero,
      ),
      child: PageStorage(
        bucket: _pageStorage,
        child: HeroControllerScope.none(
          child: Navigator(
            key: _navigator,
            observers: [_navigation],
            onGenerateInitialRoutes: (_, _) => [
              MaterialPageRoute<void>(
                builder: _buildMainPane,
                requestFocus: false,
              ),
              if (widget.initialDetail case final detail?)
                _SettingsDetailRoute<dynamic>(
                  title: '',
                  hasOwnTitle: true,
                  reducedMotion: true,
                  builder: detail,
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _buildMainPane(BuildContext context) {
    final _SettingsPaneScope(:selected, :catalog, :query) = context
        .dependOnInheritedWidgetOfExactType<_SettingsPaneScope>()!;
    return DesktopContentMotion(
      revision: (selected.id, query.isNotEmpty),
      child: query.isNotEmpty
          ? _searchResults(context, catalog, query)
          : _categoryBody(context, selected),
    );
  }

  Widget _categoryBody(BuildContext context, DesktopSettingsCategory category) {
    if (category.bodyBuilder case final builder?) {
      return KeyedSubtree(
        key: PageStorageKey(category.id),
        child: builder(context),
      );
    }
    return SingleChildScrollView(
      key: PageStorageKey(category.id),
      padding: const EdgeInsets.fromLTRB(18, 17, 18, 24),
      child: DesktopSettingContent(
        category: category,
        rowKey: (entry) => _rowKey(category.id, entry),
        revealedEntryId: _revealedEntryId,
        revealRevision: _revealRevision,
      ),
    );
  }

  // Former preference names stay searchable without exposing another writer
  // or a category reset for the active layout.
  ({String title, StudioArea area})? _layoutMatch(
    BuildContext context,
    String query,
  ) {
    final l10n = context.l10n;
    final tokens = query.toLowerCase().split(RegExp(r'\s+'));
    const common = '${StudioButton.title} layout';
    if (tokens.every(common.contains)) {
      return (title: StudioButton.title, area: .home);
    }
    final sidebar = [
      common,
      l10n.desktopSettingsSidebarShortcuts,
      l10n.desktopSettingsAliasSidebar,
      for (final locale in DesktopSettingsCatalog.searchLocales)
        ...locale.desktopSettingsAliasStudioSidebar.split('|'),
    ].join(' ').toLowerCase();
    // Destination names qualify a sidebar query, but must not hijack other
    // results when searching for "history" or "downloads" on their own.
    if (tokens.any(sidebar.contains)) {
      final labels = DesktopSidebarShortcut.values
          .map((item) => item.localizedLabel(l10n))
          .join(' ')
          .toLowerCase();
      if (tokens.every('$sidebar $labels'.contains)) {
        return (title: l10n.desktopSettingsSidebarShortcuts, area: .sidebar);
      }
    }
    final home = [
      common,
      l10n.desktopSettingsHomeCardDensity,
      l10n.settingsHomeRecommendationFeed,
      for (final locale in DesktopSettingsCatalog.searchLocales)
        ...locale.desktopSettingsAliasStudioHome.split('|'),
    ].join(' ').toLowerCase();
    if (tokens.every(home.contains)) {
      return (title: l10n.desktopSettingsHomeCardDensity, area: .home);
    }
    return null;
  }

  Widget _searchResults(
    BuildContext context,
    DesktopSettingsCatalog catalog,
    String query,
  ) {
    final matches = catalog.search(query);
    final theme = Theme.of(context);
    final layoutMatch =
        catalog.categories.any((category) => category.id == .enhancements)
        ? _layoutMatch(context, query)
        : null;
    if (matches.isEmpty && layoutMatch == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Text(
            context.l10n.desktopSettingsEmptySearch,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return ListView.separated(
      key: ValueKey(query),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
      itemCount: matches.length + (layoutMatch == null ? 0 : 1),
      itemBuilder: (context, index) {
        if (layoutMatch != null && index == 0) {
          return ListTile(
            key: const ValueKey('settings-search-layout'),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            tileColor: theme.colorScheme.surfaceContainerLow,
            leading: const Icon(StudioButton.icon),
            title: Text(layoutMatch.title),
            onTap: () => _openLayout(layoutMatch.area),
          );
        }
        final match = matches[index - (layoutMatch == null ? 0 : 1)];
        if (match.category.id == .scripts) {
          return ListTile(
            key: const ValueKey('settings-search-scripts'),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            tileColor: theme.colorScheme.surfaceContainerLow,
            leading: Icon(match.category.icon),
            title: Text(match.category.title),
            onTap: () => _select(match.category.id),
          );
        }
        return Material(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  key: ValueKey(
                    'settings-reveal-${match.category.id.name}-${match.entry.id}',
                  ),
                  onPressed: () => _reveal(match),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsetsDirectional.fromSTEB(13, 4, 13, 4),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: theme.textTheme.labelMedium,
                  ),
                  child: Text(
                    '${match.category.title} › ${match.section.title}',
                  ),
                ),
              ),
              DesktopSettingRow(
                key: ValueKey((match.category.id, match.entry.id)),
                entry: match.entry,
              ),
            ],
          ),
        );
      },
      separatorBuilder: (_, _) => const SizedBox(height: 9),
    );
  }
}

class _SettingsPaneScope extends InheritedWidget {
  const _SettingsPaneScope({
    required this.selected,
    required this.catalog,
    required this.query,
    required super.child,
  });

  final DesktopSettingsCategory selected;
  final DesktopSettingsCatalog catalog;
  final String query;

  @override
  bool updateShouldNotify(_SettingsPaneScope oldWidget) => true;
}

class _SettingsNavigatorObserver extends GetObserver {
  _SettingsNavigatorObserver(this.onChanged);

  final VoidCallback onChanged;
  Route<dynamic>? _top;

  bool get canGoBack => _top?.isFirst == false;
  _SettingsDetailRoute<dynamic>? get detail => switch (_top) {
    final _SettingsDetailRoute<dynamic> route => route,
    _ => null,
  };

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    super.didChangeTop(topRoute, previousTopRoute);
    _top = topRoute;
    onChanged();
  }
}

class _SettingsDetailRoute<T> extends GetPageRoute<T> {
  _SettingsDetailRoute({
    required this.title,
    required this.hasOwnTitle,
    required this.reducedMotion,
    required WidgetBuilder builder,
  }) : super(page: () => Builder(builder: builder));

  final String title;
  final bool hasOwnTitle;
  final bool reducedMotion;

  // The window header already owns Back. Suppress only the AppBar's
  // automatic duplicate, leaving actions and Navigator.maybePop intact.
  @override
  bool get impliesAppBarDismissal => false;

  @override
  Duration get transitionDuration =>
      reducedMotion ? Duration.zero : DesktopMotion.enter;

  @override
  Duration get reverseTransitionDuration =>
      reducedMotion ? Duration.zero : DesktopMotion.exit;

  @override
  DelegatedTransitionBuilder? get delegatedTransition => null;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => DesktopMotion.transition(context, animation, child, scale: 1);
}
