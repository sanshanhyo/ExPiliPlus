import 'package:yuri/pages/home/widgets/mobile_home_fallback.dart';
import 'package:yuri/common/widgets/visual_effects.dart';

import 'dart:async' show unawaited;
import 'dart:ui' show ImageFilter;

import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/back_detector.dart';
import 'package:yuri/common/widgets/custom_height_widget.dart';
import 'package:yuri/common/widgets/desktop_motion.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/retained_page_activity.dart';
import 'package:yuri/common/widgets/scroll_physics.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/common/home_tab_type.dart';
import 'package:yuri/models/common/nav_bar_config.dart';
import 'package:yuri/pages/common/common_page.dart';
import 'package:yuri/pages/home/controller.dart';
import 'package:yuri/pages/home/widgets/desktop_search_bar.dart';
import 'package:yuri/pages/home/widgets/desktop_home_modules.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/pages/main/controller.dart';
import 'package:yuri/pages/main/widgets/desktop_shortcut_help.dart';
import 'package:yuri/pages/mine/controller.dart';
import 'package:yuri/pages/rcmd/controller.dart';
import 'package:yuri/pages/rcmd/view.dart';
import 'package:yuri/pages/rcmd/widgets/desktop_feed_toolbar.dart';
import 'package:yuri/pages/search/widgets/home_search_flight.dart';
import 'package:yuri/utils/extension/get_ext.dart';
import 'package:yuri/utils/desktop_chrome.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/feed_back.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:window_manager/window_manager.dart' show DragToMoveArea;

bool mobileChannelsBelowFeed(StudioLayout layout) {
  final ids = layout.resolvedItems(.home);
  return ids.indexOf('header') > ids.indexOf('feed');
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends CommonPageState<HomePage>
    with AutomaticKeepAliveClientMixin {
  final _homeController = Get.putOrFind(HomeController.new);
  final _mainController = Get.find<MainController>();
  final _searchFlight = HomeSearchFlight();
  final _moduleSearchFlight = HomeSearchFlight();
  final _desktopSearchController = TextEditingController();
  final _desktopSearchFocus = FocusNode();
  late final _mouseNavigationHandler = _handleDesktopMouseNavigation;

  @override
  void initState() {
    super.initState();
    if (PlatformUtils.isDesktop) {
      BackDetector.desktopNavigationHandler = _mouseNavigationHandler;
    }
  }

  @override
  void dispose() {
    if (PlatformUtils.isDesktop) {
      if (BackDetector.desktopNavigationHandler == _mouseNavigationHandler) {
        BackDetector.desktopNavigationHandler = null;
      }
    }
    _desktopSearchController.dispose();
    _desktopSearchFocus.dispose();
    super.dispose();
  }

  bool get _isDesktopHomeVisible =>
      mounted &&
      _mainController.navigationBars[_mainController.selectedIndex.value] ==
          NavigationBarType.home;

  bool get _isRecommendationTab =>
      _homeController.tabs.isNotEmpty &&
      _homeController.tabs[_homeController.tabController.index] ==
          HomeTabType.rcmd;

  bool _handleDesktopMouseNavigation(bool forward) {
    if (!_isDesktopHomeVisible ||
        !_isRecommendationTab ||
        !isDesktopShortcutRouteCurrent(context)) {
      return false;
    }
    final controller = Get.putOrFind(RcmdController.new);
    if (forward) {
      controller.desktopNext();
    } else {
      controller.desktopPrevious();
    }
    return true;
  }

  void _refreshDesktopCategory() {
    if (_isRecommendationTab) {
      Get.putOrFind(RcmdController.new).toTopAndRefresh();
    } else {
      unawaited(_homeController.showRefresh());
    }
  }

  @override
  bool get needsCorrection =>
      !PlatformUtils.isDesktop && _homeController.hideTopBar;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final isDesktop = _mainController.useDesktopNavigation;
    Widget tabBar;
    if (_homeController.tabs.length > 1 ||
        (isDesktop && _homeController.tabs.isNotEmpty)) {
      tabBar = Padding(
        padding: EdgeInsets.only(top: isDesktop ? 0 : 4),
        child: SizedBox(
          height: 42,
          width: double.infinity,
          child: TabBar(
            controller: _homeController.tabController,
            indicatorAnimation: isDesktop
                ? null
                : MediaQuery.disableAnimationsOf(context)
                ? TabIndicatorAnimation.linear
                : TabIndicatorAnimation.elastic,
            tabs: _homeController.tabs
                .map((e) => Tab(text: e.localizedLabel(context.l10n)))
                .toList(),
            isScrollable: true,
            dividerColor: Colors.transparent,
            dividerHeight: 0,
            splashBorderRadius: Style.mdRadius,
            tabAlignment: isDesktop ? TabAlignment.start : TabAlignment.center,
            onTap: (_) {
              feedBack();
              if (!_homeController.tabController.indexIsChanging) {
                _homeController.animateToTop();
              }
            },
          ),
        ),
      );
      if (!isDesktop &&
          !_mainController.usePhoneNavigation &&
          _homeController.hideTopBar &&
          _mainController.barHideType == .instant) {
        tabBar = Material(
          color: theme.colorScheme.surface,
          child: tabBar,
        );
      }
    } else {
      tabBar = const SizedBox(height: 6);
    }
    if (_mainController.usePhoneNavigation &&
        !_mainController.useSideBar &&
        MediaQuery.isPortraitOf(context)) {
      return ValueListenableBuilder(
        valueListenable: StudioLayout.listenable,
        builder: (_, layout, _) => _phoneHome(theme, tabBar, layout),
      );
    }
    if (!isDesktop) {
      return ValueListenableBuilder(
        valueListenable: StudioLayout.listenable,
        builder: (context, layout, _) {
          final bottom = mobileChannelsBelowFeed(layout);
          final detached = _hasDetachedSearch(layout);
          return Column(
            children: [
              if (!_mainController.useSideBar &&
                  MediaQuery.isPortraitOf(context))
                customAppBar(theme, detached: detached),
              if (!bottom) tabBar,
              Expanded(child: _mobileFeed(theme, detached: detached)),
              if (bottom) SafeArea(top: false, child: tabBar),
            ],
          );
        },
      );
    }
    final feed = AnimatedBuilder(
      animation: _homeController.tabController,
      builder: (context, child) => DesktopContentMotion(
        revision: _homeController.tabController.index,
        child: child!,
      ),
      child: tabBarView(
        controller: _homeController.tabController,
        children: [
          for (final (index, tab) in _homeController.tabs.indexed)
            if (tab == HomeTabType.rcmd || tab == HomeTabType.live)
              ListenableBuilder(
                listenable: _homeController.tabController,
                builder: (context, child) => TickerMode(
                  enabled: _homeController.tabController.index == index,
                  child: child!,
                ),
                child: tab.page,
              )
            else
              tab.page,
        ],
        switchImmediately: true,
      ),
    );
    final hasCategory = _homeController.tabs.isNotEmpty;
    return DesktopShortcutScope(
      page: .home,
      isVisible: () => _isDesktopHomeVisible,
      hasRecommendationHistory: () => _isRecommendationTab,
      onFocusSearch: () =>
          focusDesktopSearch(_desktopSearchFocus, _desktopSearchController),
      onRefresh: hasCategory ? _refreshDesktopCategory : null,
      onBackToTop: hasCategory ? _homeController.animateToTop : null,
      child: ValueListenableBuilder(
        valueListenable: StudioLayout.listenable,
        child: feed,
        builder: (context, studio, content) {
          final detached =
              studio.items(StudioArea.home)?.contains('search') == true;
          return DesktopHomeModules(
            layout: studio,
            header: desktopHeader(tabBar, showSearch: !detached),
            search: detached ? _desktopSearch() : null,
            feed: content!,
          );
        },
      ),
    );
  }

  bool _hasDetachedSearch(StudioLayout layout) =>
      layout.resolvedItems(.home).contains('search');

  Widget _mobileFeed(
    ThemeData theme, {
    required bool detached,
    double inset = 0,
  }) {
    final hasFeed = _homeController.tabs.contains(HomeTabType.rcmd);
    final search = detached
        ? Row(children: [searchBar(theme, glass: true, module: true)])
        : null;
    return onBuild(
      tabBarView(
        controller: _homeController.tabController,
        children: [
          for (final (index, tab) in _homeController.tabs.indexed)
            RetainedPageActivity.tab(
              controller: _homeController.tabController,
              index: index,
              child: tab == HomeTabType.rcmd
                  ? RcmdPage(
                      topInset: inset,
                      moduleSearch: search,
                    )
                  : Padding(
                      padding: EdgeInsets.only(top: inset),
                      child: !hasFeed && index == 0
                          ? MobileHomeFallback(
                              layout: StudioLayout.current,
                              search: search,
                              child: tab.page,
                            )
                          : tab.page,
                    ),
            ),
        ],
      ),
    );
  }

  static final _toolbarBlur = ImageFilter.blur(sigmaX: 12, sigmaY: 12);

  Widget _phoneHome(ThemeData theme, Widget tabs, StudioLayout studio) {
    final detached = _hasDetachedSearch(studio);
    final bottom = mobileChannelsBelowFeed(studio);
    final colors = theme.colorScheme;
    final effects = VisualEffects.of(context);
    final tabHeight = bottom
        ? 0.0
        : _homeController.tabs.length > 1
        ? 46.0
        : 6.0;
    final toolbar = Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 44,
            child: Center(
              child: userAvatar(
                theme: theme,
                mainController: _mainController,
                l10n: context.l10n,
                onPressed: _mainController.toMinePage,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (detached) _searchShortcut() else searchBar(theme, glass: true),
          Obx(
            () => _mainController.accountService.isLogin.value
                ? Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.onSurface.withValues(alpha: .055),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: colors.onSurface.withValues(alpha: .09),
                        ),
                      ),
                      child: SizedBox.square(
                        dimension: 44,
                        child: msgBadge(_mainController, context.l10n),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
    Widget layout(double visible) {
      final inset = visible + tabHeight;
      return Stack(
        fit: StackFit.expand,
        children: [
          _mobileFeed(theme, detached: detached, inset: inset),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ClipRect(
              child: BackdropFilter(
                enabled: effects.blur,
                filter: _toolbarBlur,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        colors.surface.withValues(alpha: effects.opacity(.94)),
                        colors.surface.withValues(alpha: effects.opacity(.78)),
                        colors.surface.withValues(alpha: effects.opacity(.66)),
                      ],
                    ),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipRect(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            heightFactor: visible / Style.topBarHeight,
                            child: SizedBox(
                              height: Style.topBarHeight,
                              child: toolbar,
                            ),
                          ),
                        ),
                        if (!bottom) tabs,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    Widget shell(double height) => Column(
      children: [
        Expanded(child: layout(height)),
        if (bottom) SafeArea(top: false, child: tabs),
      ],
    );
    if (_homeController.hideTopBar) {
      if (_mainController.barOffset case final offset?) {
        return Obx(() => shell(Style.topBarHeight - offset.value));
      }
      if (_homeController.showTopBar case final show?) {
        return Obx(
          () => TweenAnimationBuilder<double>(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            tween: Tween(end: show.value ? Style.topBarHeight : 0.0),
            builder: (_, value, _) => shell(value),
          ),
        );
      }
    }
    return shell(Style.topBarHeight);
  }

  Widget _desktopSearch() => Obx(() {
    final defaultSearch = _homeController.defaultSearch.value;
    return DesktopSearchBar(
      controller: _desktopSearchController,
      focusNode: _desktopSearchFocus,
      hintText: _homeController.enableSearchWord ? defaultSearch : null,
    );
  });

  Widget desktopHeader(Widget tabBar, {required bool showSearch}) {
    return SizedBox(
      height: DesktopChrome.headerHeight,
      child: Padding(
        padding: DesktopChrome.headerInsets.add(
          const EdgeInsets.symmetric(horizontal: 12),
        ),
        child: AnimatedBuilder(
          animation: _homeController.tabController,
          builder: (context, _) => LayoutBuilder(
            builder: (context, constraints) {
              final searchWidth = (constraints.maxWidth * 0.34)
                  .clamp(144.0, 360.0)
                  .toDouble();
              final compact = constraints.maxWidth < 720;
              return Row(
                children: [
                  Expanded(child: DragToMoveArea(child: tabBar)),
                  if (_isRecommendationTab) ...[
                    const SizedBox(width: 8),
                    DesktopFeedToolbar(
                      controller: Get.putOrFind(RcmdController.new),
                      compact: compact,
                    ),
                  ],
                  if (showSearch) ...[
                    const SizedBox(width: 12),
                    SizedBox(width: searchWidth, child: _desktopSearch()),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _searchShortcut() => Expanded(
    child: Align(
      alignment: AlignmentDirectional.centerEnd,
      child: IconButton(
        tooltip: context.l10n.commonSearch,
        onPressed: () => _openSearch(Pref.homeSearchAutoFocus, null),
        icon: const Icon(Icons.search_outlined),
      ),
    ),
  );

  Widget customAppBar(ThemeData theme, {required bool detached}) {
    const padding = EdgeInsets.fromLTRB(14, 6, 14, 0);
    final child = Row(
      children: [
        if (detached) _searchShortcut() else searchBar(theme),
        const SizedBox(width: 4),
        msgBadge(_mainController, context.l10n),
        const SizedBox(width: 8),
        userAvatar(
          theme: theme,
          mainController: _mainController,
          l10n: context.l10n,
        ),
      ],
    );
    if (_homeController.hideTopBar) {
      if (_mainController.barOffset case final barOffset?) {
        return Obx(
          () {
            final offset = barOffset.value;
            return CustomHeightWidget(
              offset: Offset(0, -offset),
              height: Style.topBarHeight - offset,
              child: Padding(
                padding: padding,
                child: child,
              ),
            );
          },
        );
      }
      if (_homeController.showTopBar case final showTopBar?) {
        return Obx(() {
          final showSearchBar = showTopBar.value;
          return AnimatedOpacity(
            opacity: showSearchBar ? 1 : 0,
            duration: const Duration(milliseconds: 300),
            child: AnimatedContainer(
              curve: Curves.easeInOutCubicEmphasized,
              duration: const Duration(milliseconds: 500),
              height: showSearchBar ? Style.topBarHeight : 0,
              padding: padding,
              child: child,
            ),
          );
        });
      }
    }
    return Container(
      height: Style.topBarHeight,
      padding: padding,
      child: child,
    );
  }

  void _openSearch(bool focus, HomeSearchFlight? flight) {
    Get.toNamed(
      '/search',
      arguments: flight,
      parameters: {
        'focus': focus ? '1' : '0',
        if (_homeController.enableSearchWord)
          'hintText': _homeController.defaultSearch.value,
      },
    );
  }

  Widget searchBar(ThemeData theme, {bool glass = false, bool module = false}) {
    final flight = module ? _moduleSearchFlight : _searchFlight;
    const borderRadius = BorderRadius.all(Radius.circular(25));
    final fly = glass && !MediaQuery.disableAnimationsOf(context);
    final field = SizedBox(
      height: 44,
      child: Material(
        borderRadius: glass ? null : borderRadius,
        shape: glass
            ? StadiumBorder(
                side: BorderSide(
                  color: theme.colorScheme.onSurface.withValues(alpha: .09),
                ),
              )
            : null,
        color: glass
            ? theme.colorScheme.onSurface.withValues(alpha: .065)
            : theme.colorScheme.onSecondaryContainer.withValues(alpha: 0.05),
        child: HomeSearchTrigger(
          borderRadius: borderRadius,
          splashColor: theme.colorScheme.primaryContainer.withValues(
            alpha: 0.3,
          ),
          onOpen: (focus) => _openSearch(focus, fly ? flight : null),
          child: Row(
            children: [
              const SizedBox(width: 14),
              Icon(
                Icons.search_outlined,
                color: theme.colorScheme.onSecondaryContainer,
                semanticLabel: context.l10n.commonSearch,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Obx(
                  () => Text(
                    _homeController.defaultSearch.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: theme.colorScheme.outline),
                  ),
                ),
              ),
              const SizedBox(width: 5),
            ],
          ),
        ),
      ),
    );
    return Expanded(
      child: fly
          ? flight.wrap(field, hint: _homeController.defaultSearch.value)
          : field,
    );
  }
}

Widget userAvatar({
  required ThemeData theme,
  required MainController mainController,
  required AppLocalizations l10n,
  VoidCallback? onPressed,
}) {
  final onTap = onPressed ?? mainController.toMinePage;
  return Semantics(
    container: true,
    button: true,
    onTap: onTap,
    excludeSemantics: true,
    identifier: 'yuri_home_profile',
    label: l10n.navigationMe,
    child: Obx(
      () {
        if (mainController.accountService.isLogin.value) {
          return Stack(
            clipBehavior: .none,
            children: [
              NetworkImgLayer(
                type: .avatar,
                width: 34,
                height: 34,
                src: mainController.accountService.face.value,
              ),
              Positioned.fill(
                child: Material(
                  type: .transparency,
                  child: InkWell(
                    onTap: onTap,
                    splashColor: theme.colorScheme.primaryContainer.withValues(
                      alpha: 0.3,
                    ),
                    customBorder: const CircleBorder(),
                  ),
                ),
              ),
              Positioned(
                right: -4,
                bottom: -4,
                child: Obx(
                  () => MineController.anonymity.value
                      ? IgnorePointer(
                          child: Container(
                            padding: const .all(2),
                            decoration: BoxDecoration(
                              shape: .circle,
                              color: theme.colorScheme.secondaryContainer,
                            ),
                            child: Icon(
                              size: 14,
                              MdiIcons.incognito,
                              color: theme.colorScheme.onSecondaryContainer,
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ],
          );
        }
        return SizedBox(
          width: 38,
          height: 38,
          child: IconButton(
            tooltip: onPressed == null ? l10n.accountTapToSignIn : null,
            style: IconButton.styleFrom(
              padding: .zero,
              backgroundColor: theme.colorScheme.onInverseSurface,
            ),
            onPressed: onTap,
            icon: Icon(
              Icons.person_rounded,
              size: 22,
              color: theme.colorScheme.primary,
            ),
          ),
        );
      },
    ),
  );
}

Widget msgBadge(
  MainController mainController,
  AppLocalizations l10n, {
  Future<void> Function()? onOpen,
  Widget Function(Widget)? labeledIcon,
}) {
  return Obx(
    () {
      if (mainController.accountService.isLogin.value) {
        final count = mainController.msgUnReadCount.value;
        final isNumBadge = mainController.msgBadgeMode == .number;
        final badge = Badge(
          isLabelVisible:
              mainController.msgBadgeMode != .hidden && count != null,
          alignment: isNumBadge
              ? const Alignment(0.0, -0.85)
              : const Alignment(1.0, -0.85),
          label: isNumBadge && count != null ? Text(count) : null,
          child: const Icon(Icons.notifications_none),
        );
        void open() => mainController.openMessages(open: onOpen);
        if (labeledIcon != null) {
          return TextButton(onPressed: open, child: labeledIcon(badge));
        }
        return IconButton(
          tooltip: l10n.navigationMessages,
          onPressed: open,
          icon: badge,
        );
      }
      return const SizedBox.shrink();
    },
  );
}
