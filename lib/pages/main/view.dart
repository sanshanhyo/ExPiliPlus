import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/pages/main/widgets/mobile_studio_navigation.dart';
import 'package:yuri/pages/audio/mobile_mini_player.dart';
import 'package:yuri/pages/audio/mobile_audio_session.dart';
import 'package:yuri/common/widgets/visual_effects.dart';

import 'dart:async' show unawaited;
import 'dart:io';

import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/desktop_motion.dart';
import 'package:yuri/common/widgets/floating_navigation_bar.dart';
import 'package:yuri/common/widgets/flutter/pop_scope.dart';
import 'package:yuri/common/widgets/flutter/tabs.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/ios_liquid_glass_bottom_bar.dart';
import 'package:yuri/common/widgets/retained_page_activity.dart';
import 'package:yuri/common/widgets/route_aware_mixin.dart';
import 'package:yuri/models/common/nav_bar_config.dart';
import 'package:yuri/pages/dynamics/controller.dart';
import 'package:yuri/pages/home/view.dart';
import 'package:yuri/pages/main/controller.dart';
import 'package:yuri/pages/main/widgets/desktop_main_sidebar.dart';
import 'package:yuri/pages/main/widgets/mobile_glass_navigation.dart';
import 'package:yuri/pages/main/widgets/mobile_personal_drawer.dart';
import 'package:yuri/services/desktop_watch_history.dart';
import 'package:yuri/services/network_type_service.dart';
import 'package:yuri/utils/android/bindings.g.dart';
import 'package:yuri/utils/app_scheme.dart';
import 'package:yuri/utils/desktop/tray_controller.dart';
import 'package:yuri/utils/desktop/window_controller.dart';
import 'package:yuri/utils/desktop_chrome.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/extension/theme_ext.dart';
import 'package:yuri/utils/mobile_observer.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/app/app_shutdown.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nativeapi/nativeapi.dart' as nativeapi;
import 'package:window_manager/window_manager.dart' show WindowCaption;

class MainApp extends StatefulWidget {
  const MainApp({super.key, this.deferStartupActions = false});

  final bool deferStartupActions;

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends PopScopeState<MainApp>
    with RouteAware, RouteAwareMixin, WidgetsBindingObserver {
  late final MainController _mainController;
  late EdgeInsets _padding;
  late ThemeData theme;
  Brightness? _brightness;

  @override
  bool get initCanPop => false;

  @override
  void initState() {
    super.initState();
    _mainController = Get.put(
      MainController(deferStartupActions: widget.deferStartupActions),
    );
    if (PlatformUtils.isDesktop) {
      WidgetsBinding.instance.addObserver(this);
    }
    if (PlatformUtils.isMobile) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await NetworkTypeService.start();
      });
    }
    addObserverMobile(this);
    if (PlatformUtils.isDesktop) {
      WindowController.instance.init();
      TrayController.instance.init();
      unawaited(DesktopWatchHistory.instance.refresh());
    }
    if (!widget.deferStartupActions && !Platform.isMacOS) {
      PiliScheme.init();
    }
  }

  @override
  void didUpdateWidget(MainApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deferStartupActions && !widget.deferStartupActions) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _mainController.checkStartupUpdate();
        if (!Platform.isMacOS) PiliScheme.init();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _padding = MediaQuery.viewPaddingOf(context);
    if (_mainController.usePhoneNavigation) {
      _mainController.phonePages.effects = VisualEffects.of(context);
    }
    _mainController.reduceMotion = MediaQuery.disableAnimationsOf(context);
    theme = Theme.of(context);
    final brightness = theme.brightness;
    NetworkImgLayer.reduce =
        NetworkImgLayer.reduceLuxColor != null && brightness.isDark;
    if (PlatformUtils.isDesktop) {
      if (_brightness != brightness) {
        _brightness = brightness;
        nativeapi.Application.instance.setBrightness(
          brightness == .dark ? .dark : .light,
        );
      }
    }
    if (PlatformUtils.isDesktop || _mainController.useSideBar) {
      _mainController.useBottomNav = false;
    } else {
      _mainController.useBottomNav = MediaQuery.isPortraitOf(context);
    }
  }

  @override
  void didPopNext() {
    addObserverMobile(this);
    if (PlatformUtils.isDesktop || DesktopWatchHistory.instance.mobileListening) {
      unawaited(DesktopWatchHistory.instance.refresh());
    }
    _mainController
      ..checkUnreadDynamic()
      ..checkDefaultSearch(true)
      ..checkUnread(_mainController.useBottomNav);
    super.didPopNext();
  }

  @override
  void didPushNext() {
    removeObserverMobile(this);
    super.didPushNext();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (PlatformUtils.isDesktop || DesktopWatchHistory.instance.mobileListening) {
        unawaited(DesktopWatchHistory.instance.refresh());
      }
      _mainController
        ..checkUnreadDynamic()
        ..checkDefaultSearch(true)
        ..checkUnread(_mainController.useBottomNav);
    }
  }

  @override
  void dispose() {
    if (PlatformUtils.isDesktop) {
      WidgetsBinding.instance.removeObserver(this);
      WindowController.instance.dispose();
      TrayController.instance.dispose();
    }
    removeObserverMobile(this);
    PiliScheme.listener?.cancel();
    if (PlatformUtils.isMobile) MobileAudioSession.instance.shutdown();
    unawaited(appShutdown.run());
    super.dispose();
  }

  @pragma('vm:prefer-inline')
  static void _onBack() {
    if (Platform.isAndroid) {
      AndroidHelper.back();
    }
  }

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {
    if (didPop) return;
    final shell = _mainController.drawerHostKey.currentState;
    if (shell != null && shell.isDrawerOpen) {
      shell.back();
      return;
    }
    if (_mainController.directExitOnBack) {
      _onBack();
    } else {
      if (_mainController.selectedIndex.value !=
          _mainController.visibleFirstPage) {
        _mainController
          ..setIndex(_mainController.visibleFirstPage)
          ..barOffset?.value = 0.0
          ..showBottomBar?.value = true
          ..setSearchBar();
      } else {
        _onBack();
      }
    }
  }

  Widget get _bottomNav => ValueListenableBuilder(
    valueListenable: StudioLayout.listenable,
    builder: (context, layout, _) {
      return Obx(() => _buildBottomNav(layout) ?? const SizedBox.shrink());
    },
  );

  Widget? _buildBottomNav(StudioLayout layout) {
    final showSearch =
        _mainController.showHomeSearchButton.value &&
        !_mainController.usePhoneNavigation;
    Widget? bottomNav;
    if (_mainController.navigationBars.length + (showSearch ? 1 : 0) > 1) {
      if (StudioLayout.mobile && customNavigation(layout)) {
        bottomNav = _mainController.usePhoneNavigation
            ? MobileGlassNavigation(controller: _mainController, layout: layout)
            : MobileStudioNavigation(
                controller: _mainController,
                layout: layout,
              );
      } else if (_mainController.usePhoneNavigation) {
        bottomNav = MobileGlassNavigation(controller: _mainController);
      } else if (_mainController.floatingNavBar) {
        bottomNav = Obx(
          () {
            final fallback = FloatingNavigationBar(
              onDestinationSelected: _mainController.onBottomNavigationSelected,
              selectedIndex: _mainController.bottomNavigationIndex,
              destinations: [
                if (showSearch)
                  FloatingNavigationDestination(
                    label: context.l10n.commonSearch,
                    icon: const Icon(Icons.search_outlined),
                  ),
                ..._mainController.navigationBars.map(
                  (e) => FloatingNavigationDestination(
                    label: e.localizedLabel(context.l10n),
                    icon: _buildIcon(type: e),
                    selectedIcon: _buildIcon(type: e, selected: true),
                  ),
                ),
              ],
            );
            if (!Platform.isIOS) return fallback;
            return IosLiquidGlassBottomBar(
              destinations: [
                for (final item in _mainController.navigationBars)
                  (id: item.name, label: item.localizedLabel(context.l10n)),
              ],
              selectedIndex: _mainController.selectedIndex.value,
              onDestinationSelected: _mainController.setIndex,
              showSearch: showSearch,
              searchLabel: context.l10n.commonSearch,
              onSearch: () => Get.toNamed('/search'),
              badgeCount: _mainController.dynamicBadgeMode == .hidden
                  ? 0
                  : _mainController.dynCount.value,
              badgeDot: _mainController.dynamicBadgeMode == .point,
              fallback: fallback,
            );
          },
        );
      } else if (_mainController.enableMYBar) {
        bottomNav = Obx(
          () => NavigationBar(
            maintainBottomViewPadding: true,
            onDestinationSelected: _mainController.onBottomNavigationSelected,
            selectedIndex: _mainController.bottomNavigationIndex,
            destinations: [
              if (showSearch)
                NavigationDestination(
                  label: context.l10n.commonSearch,
                  icon: const Icon(Icons.search_outlined),
                ),
              ..._mainController.navigationBars.map(
                (e) => NavigationDestination(
                  label: e.localizedLabel(context.l10n),
                  icon: _buildIcon(type: e),
                  selectedIcon: _buildIcon(type: e, selected: true),
                ),
              ),
            ],
          ),
        );
      } else {
        bottomNav = Obx(
          () => BottomNavigationBar(
            currentIndex: _mainController.bottomNavigationIndex,
            onTap: _mainController.onBottomNavigationSelected,
            iconSize: 16,
            selectedFontSize: 12,
            unselectedFontSize: 12,
            type: .fixed,
            items: [
              if (showSearch)
                BottomNavigationBarItem(
                  label: context.l10n.commonSearch,
                  icon: const Icon(Icons.search_outlined),
                ),
              ..._mainController.navigationBars.map(
                (e) => BottomNavigationBarItem(
                  label: e.localizedLabel(context.l10n),
                  icon: _buildIcon(type: e),
                  activeIcon: _buildIcon(type: e, selected: true),
                ),
              ),
            ],
          ),
        );
      }

      if (_mainController.hideBottomBar) {
        if (_mainController.barOffset case final barOffset?) {
          return Obx(
            () => FractionalTranslation(
              translation: Offset(
                0.0,
                barOffset.value / Style.topBarHeight,
              ),
              child: bottomNav,
            ),
          );
        }
        if (_mainController.showBottomBar case final showBottomBar?) {
          return Obx(
            () => AnimatedSlide(
              curve: Curves.easeInOutCubicEmphasized,
              duration: const Duration(milliseconds: 500),
              offset: Offset(0, showBottomBar.value ? 0 : 1),
              child: bottomNav,
            ),
          );
        }
      }
    }

    return bottomNav;
  }

  Widget _sideBar() {
    if (PlatformUtils.isDesktop) {
      return DesktopMainSidebar(controller: _mainController);
    }
    if (_mainController.navigationBars.length > 1) {
      if (MediaQuery.isTabletOf(context) && _mainController.optTabletNav) {
        return Padding(
          padding: const .only(top: 25),
          child: MediaQuery.removePadding(
            context: context,
            removeRight: true,
            child: Obx(
              () => DrawerTheme(
                data: DrawerThemeData(
                  width:
                      (_mainController.hideSideBarLabel ? 80 : 130) +
                      _padding.left,
                ),
                child: NavigationDrawer(
                  /// apply `lib/scripts/navigation_drawer.patch`
                  flex: 5,
                  backgroundColor: Colors.transparent,
                  onDestinationSelected: _mainController.setIndex,
                  selectedIndex: _mainController.selectedIndex.value,
                  header: Expanded(
                    flex: 4,
                    child: userAndSearchVertical(theme),
                  ),
                  tilePadding: const .symmetric(vertical: 5, horizontal: 12),
                  indicatorShape: _mainController.hideSideBarLabel
                      ? const RoundedRectangleBorder(
                          borderRadius: .all(.circular(12)),
                        )
                      : const RoundedRectangleBorder(
                          borderRadius: .all(.circular(16)),
                        ),
                  children: _mainController.navigationBars
                      .map(
                        (e) => NavigationDrawerDestination(
                          label: _mainController.hideSideBarLabel
                              ? Semantics(
                                  label: e.localizedLabel(context.l10n),
                                  child: const SizedBox.shrink(),
                                )
                              : Text(e.localizedLabel(context.l10n)),
                          icon: _buildIcon(type: e),
                          selectedIcon: _buildIcon(
                            type: e,
                            selected: true,
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          ),
        );
      }
      return Obx(
        () => NavigationRail(
          groupAlignment: 0.5,
          labelType: _mainController.hideSideBarLabel ? .none : .selected,
          leading: userAndSearchVertical(theme),
          backgroundColor: Colors.transparent,
          onDestinationSelected: _mainController.setIndex,
          selectedIndex: _mainController.selectedIndex.value,
          destinations: _mainController.navigationBars
              .map(
                (e) => NavigationRailDestination(
                  label: Text(e.localizedLabel(context.l10n)),
                  icon: _buildIcon(type: e),
                  selectedIcon: _buildIcon(type: e, selected: true),
                ),
              )
              .toList(),
        ),
      );
    }
    return Container(
      width: 80,
      margin: .only(top: 12 + _padding.top, left: _padding.left),
      child: userAndSearchVertical(theme),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget child;
    if (PlatformUtils.isDesktop) {
      child = Obx(
        () => DesktopDestinationView(
          selectedIndex: _mainController.selectedIndex.value,
          animated: _mainController.mainTabBarView,
          children: _mainController.navigationBars.map((i) => i.page).toList(),
        ),
      );
    } else if (_mainController.mainTabBarView &&
        !_mainController.usePhoneNavigation) {
      child = CustomTabBarView(
        scrollDirection: _mainController.useBottomNav ? .horizontal : .vertical,
        physics: const NeverScrollableScrollPhysics(),
        controller: _mainController.controller,
        children: _mainController.navigationBars.map((i) => i.page).toList(),
      );
    } else {
      child = PageView(
        physics: const NeverScrollableScrollPhysics(),
        controller: _mainController.controller,
        children: [
          for (final (index, bar) in _mainController.navigationBars.indexed)
            RetainedPageActivity.page(
              controller: _mainController.controller as PageController,
              index: index,
              child: bar.page,
            ),
        ],
      );
    }

    Widget? bottomNav;
    if (_mainController.useBottomNav) {
      bottomNav = _bottomNav;
      child = Row(children: [Expanded(child: child)]);
    } else {
      child = Row(
        children: [
          if (PlatformUtils.isMobile)
            ValueListenableBuilder(
              valueListenable: StudioLayout.listenable,
              builder: (_, layout, _) => customNavigation(layout)
                  ? MobileStudioNavigation(
                      controller: _mainController,
                      layout: layout,
                      vertical: true,
                      leading: userAndSearchVertical(theme),
                    )
                  : _sideBar(),
            )
          else
            _sideBar(),
          VerticalDivider(
            width: 1,
            endIndent: _padding.bottom,
            color: theme.colorScheme.outline.withValues(alpha: 0.06),
          ),
          Expanded(child: child),
        ],
      );
    }

    final body = Padding(
      padding: EdgeInsets.only(
        left: _mainController.useBottomNav ? _padding.left : 0.0,
        right: _padding.right,
      ),
      child: child,
    );
    if (DesktopChrome.showWindowsCaption) {
      child = Obx(
        () => _buildScaffold(
          body,
          bottomNav,
          inlineWindowCaption:
              _mainController.navigationBars[_mainController
                      .selectedIndex
                      .value] ==
                  NavigationBarType.home ||
              _mainController.navigationBars[_mainController
                      .selectedIndex
                      .value] ==
                  NavigationBarType.dynamics,
        ),
      );
    } else {
      child = _buildScaffold(body, bottomNav);
    }

    if (PlatformUtils.isMobile) {
      child = AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: theme.brightness.reverse,
        ),
        child: child,
      );
    }

    return child;
  }

  Widget _buildScaffold(
    Widget body,
    Widget? bottomNav, {
    bool inlineWindowCaption = false,
  }) {
    final showCaptionRow =
        DesktopChrome.showWindowsCaption && !inlineWindowCaption;
    Widget child = Scaffold(
      extendBody: true,
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        toolbarHeight: showCaptionRow ? 32 : 0,
        flexibleSpace: showCaptionRow
            ? WindowCaption(
                backgroundColor: theme.colorScheme.surface,
                brightness: theme.brightness,
              )
            : null,
      ),
      body: body,
      bottomNavigationBar: PlatformUtils.isMobile
          ? MobileAudioDock(navigation: bottomNav)
          : bottomNav,
    );
    if (_mainController.usePhoneNavigation) {
      child = MobileDrawerHost(
        key: _mainController.drawerHostKey,
        hasAuthorWheel: () =>
            _mainController.navigationBars[_mainController
                    .selectedIndex
                    .value] ==
                NavigationBarType.dynamics &&
            Get.isRegistered<DynamicsController>() &&
            Get.find<DynamicsController>().canUseAuthorWheel,
        child: child,
      );
    }
    if (DesktopChrome.showWindowsCaption) {
      child = Stack(
        children: [
          child,
          if (inlineWindowCaption)
            Positioned(
              top: 0,
              right: 0,
              width: DesktopChrome.windowsCaptionWidth,
              height: 32,
              child: WindowCaption(
                backgroundColor: theme.colorScheme.surface,
                brightness: theme.brightness,
              ),
            ),
        ],
      );
    }
    return child;
  }

  Widget _buildIcon({required NavigationBarType type, bool selected = false}) =>
      mainDestinationIcon(_mainController, type: type, selected: selected);

  Widget userAndSearchVertical(ThemeData theme) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        userAvatar(
          theme: theme,
          mainController: _mainController,
          l10n: l10n,
        ),
        const SizedBox(height: 8),
        msgBadge(_mainController, l10n),
        IconButton(
          tooltip: l10n.commonSearch,
          icon: Icon(
            Icons.search_outlined,
            semanticLabel: l10n.commonSearch,
          ),
          onPressed: () => Get.toNamed('/search'),
        ),
      ],
    );
  }
}
