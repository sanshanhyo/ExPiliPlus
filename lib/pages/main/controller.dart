import 'package:yuri/pages/studio/studio_layout.dart';

import 'dart:async';

import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/common/widgets/view_safe_area.dart';
import 'package:yuri/features/notifications/message_unread_repository.dart';
import 'package:yuri/grpc/dyn.dart';
import 'package:yuri/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:yuri/models/common/msg/msg_unread_type.dart';
import 'package:yuri/models/common/nav_bar_config.dart';
import 'package:yuri/pages/dynamics/controller.dart';
import 'package:yuri/pages/home/controller.dart';
import 'package:yuri/pages/main/mobile_page_controller.dart';
import 'package:yuri/pages/main/widgets/mobile_personal_drawer.dart';
import 'package:yuri/pages/mine/view.dart';
import 'package:yuri/services/account_service.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/device_utils.dart';
import 'package:yuri/utils/extension/get_ext.dart';
import 'package:yuri/utils/feed_back.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:yuri/utils/update.dart';
import 'package:collection/collection.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/material.dart' as flutter show TabController;
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class MainController extends GetxController
    with GetSingleTickerProviderStateMixin, AccountMixin {
  MainController({bool? useDesktopNavigation, this.deferStartupActions = false})
    : useDesktopNavigation = useDesktopNavigation ?? PlatformUtils.isDesktop;

  final bool useDesktopNavigation;
  late final bool usePhoneNavigation =
      !useDesktopNavigation && PlatformUtils.isMobile && !DeviceUtils.isTablet;
  final drawerHostKey = GlobalKey<MobileDrawerHostState>();
  final bool deferStartupActions;
  bool _checkedUpdate = false;

  void checkStartupUpdate() {
    if (_checkedUpdate || isClosed) return;
    _checkedUpdate = true;
    if (Pref.autoUpdate) unawaited(Update.checkUpdate());
  }

  @override
  final AccountService accountService = Get.find<AccountService>();

  List<NavigationBarType> navigationBars = <NavigationBarType>[];

  RxDouble? barOffset;
  RxBool? showBottomBar;
  late final bool hideBottomBar;
  late final barHideType = Pref.barHideType;
  bool useBottomNav = true;
  late dynamic controller;
  bool reduceMotion = false;
  MobilePageController get phonePages => controller as MobilePageController;
  final RxInt selectedIndex = 0.obs;
  final showHomeSearchButton = Pref.showHomeSearchButton.obs;
  StreamSubscription? _homeSearchButtonSubscription;

  final RxInt dynCount = 0.obs;
  late DynamicBadgeMode dynamicBadgeMode;
  late bool checkDynamic = Pref.checkDynamic;
  late int dynamicPeriod = Pref.dynamicPeriod * 60 * 1000;
  late int _lastCheckDynamicAt = 0;
  late bool hasDyn = false;
  late final dynamicController = Get.putOrFind(DynamicsController.new);

  late bool hasHome = false;
  late final homeController = Get.putOrFind(HomeController.new);

  late final disableLikeMsg = Pref.disableLikeMsg;
  late DynamicBadgeMode msgBadgeMode = Pref.msgBadgeMode;
  late Set<MsgUnReadType> msgUnReadTypes = Pref.msgUnReadTypeV2;
  late final RxnString msgUnReadCount = RxnString(null);
  late int lastCheckUnreadAt = 0;
  int _unreadRequestGeneration = 0;
  int _dynamicGeneration = 0;
  static const _unread = MessageUnreadRepository();
  bool _messageCenterOpen = false;

  final enableMYBar = Pref.enableMYBar;
  final floatingNavBar = Pref.floatingNavBar;
  final useSideBar = Pref.useSideBar;
  final hideSideBarLabel = Pref.hideSideBarLabel;
  final mainTabBarView = Pref.mainTabBarView;
  late final optTabletNav = Pref.optTabletNav;

  late bool directExitOnBack = Pref.directExitOnBack;

  static const _period = 5 * 60 * 1000;
  late int _lastSelectTime = 0;

  @override
  void onInit() {
    super.onInit();
    if (!deferStartupActions) checkStartupUpdate();

    setNavBarConfig();
    if (StudioLayout.mobile && !useDesktopNavigation) {
      StudioLayout.listenable.addListener(_syncStudioPage);
    }
    _homeSearchButtonSubscription = GStorage.setting
        .watch(key: SettingBoxKey.showHomeSearchButton)
        .listen((_) {
          showHomeSearchButton.value = Pref.showHomeSearchButton;
        });

    controller = useDesktopNavigation
        ? null
        : usePhoneNavigation
        ? MobilePageController(initialPage: selectedIndex.value)
        : mainTabBarView
        ? flutter.TabController(
            animationDuration: PlatformUtils.isMobile
                ? MobilePageRoute.tabDuration(Get.context)
                : null,
            vsync: this,
            initialIndex: selectedIndex.value,
            length: navigationBars.length,
          )
        : PageController(initialPage: selectedIndex.value);

    hideBottomBar = !useSideBar && Pref.hideBottomBar;
    if (hideBottomBar) {
      switch (barHideType) {
        case .instant:
          showBottomBar = RxBool(true);
        case .sync:
          barOffset ??= RxDouble(0.0);
      }
    }

    dynamicBadgeMode = Pref.dynamicBadgeMode;

    hasDyn = navigationBars.contains(NavigationBarType.dynamics);
    if (dynamicBadgeMode != DynamicBadgeMode.hidden) {
      if (hasDyn) {
        if (checkDynamic) {
          _lastCheckDynamicAt = DateTime.now().millisecondsSinceEpoch;
        }
        getUnreadDynamic();
      }
    }

    hasHome = navigationBars.contains(NavigationBarType.home);
    if (msgBadgeMode != DynamicBadgeMode.hidden) {
      if (hasHome) {
        lastCheckUnreadAt = DateTime.now().millisecondsSinceEpoch;
        queryUnreadMsg();
      }
    }
  }

  void clearUnreadMsg() {
    _unreadRequestGeneration++;
    msgUnReadCount.value = null;
  }

  Future<void> openMessages({Future<void> Function()? open}) async {
    if (_messageCenterOpen) return;
    _messageCenterOpen = true;
    clearUnreadMsg();
    lastCheckUnreadAt = DateTime.now().millisecondsSinceEpoch;
    try {
      if (open != null) {
        await open();
      } else {
        await Get.toNamed('/whisper');
      }
    } finally {
      _messageCenterOpen = false;
      clearUnreadMsg();
      lastCheckUnreadAt = DateTime.now().millisecondsSinceEpoch;
      if (!isClosed) await queryUnreadMsg();
    }
  }

  Future<void> queryUnreadMsg([bool isChangeType = false]) async {
    final generation = ++_unreadRequestGeneration;
    if (isClosed ||
        _messageCenterOpen ||
        !accountService.isLogin.value ||
        !hasHome ||
        msgUnReadTypes.isEmpty ||
        msgBadgeMode == DynamicBadgeMode.hidden) {
      clearUnreadMsg();
      return;
    }

    final account = Accounts.main;
    final revision = Accounts.mainRevision.value;
    final types = Set<MsgUnReadType>.of(msgUnReadTypes);
    final mode = msgBadgeMode;
    final result = await _unread.query(types, disableLikeMsg: disableLikeMsg);
    if (generation != _unreadRequestGeneration ||
        isClosed ||
        !accountService.isLogin.value ||
        revision != Accounts.mainRevision.value ||
        !identical(account, Accounts.main) ||
        !hasHome ||
        msgBadgeMode != mode ||
        !const SetEquality<MsgUnReadType>().equals(types, msgUnReadTypes)) {
      return;
    }
    if (!result.confirmed || msgUnReadCount.value == result.text) {
      if (isChangeType) msgUnReadCount.refresh();
    } else {
      msgUnReadCount.value = result.text;
    }
  }

  void getUnreadDynamic() {
    if (!accountService.isLogin.value || !hasDyn) {
      return;
    }
    final generation = ++_dynamicGeneration;
    final revision = Accounts.mainRevision.value;
    DynGrpc.dynRed().then((res) {
      if (res != null &&
          !isClosed &&
          generation == _dynamicGeneration &&
          revision == Accounts.mainRevision.value &&
          accountService.isLogin.value) {
        setDynCount(res);
      }
    });
  }

  void setDynCount([int count = 0]) {
    if (!hasDyn) return;
    _dynamicGeneration++;
    dynCount.value = count;
  }

  void checkUnreadDynamic() {
    if (!hasDyn ||
        !accountService.isLogin.value ||
        dynamicBadgeMode == DynamicBadgeMode.hidden ||
        !checkDynamic) {
      return;
    }
    int now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastCheckDynamicAt >= dynamicPeriod) {
      _lastCheckDynamicAt = now;
      getUnreadDynamic();
    }
  }

  void _syncStudioPage() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isClosed || !StudioLayout.mobile) return;
      final ids = StudioLayout.current.resolvedItems(.sidebar);
      if (!ids.contains(navigationBars[selectedIndex.value].name)) {
        setIndex(_studioStartIndex(ids));
      }
    });
  }

  int get visibleFirstPage {
    if (!StudioLayout.mobile || useDesktopNavigation) return 0;
    for (final id in StudioLayout.current.resolvedItems(.sidebar)) {
      final index = navigationBars.indexWhere((bar) => bar.name == id);
      if (index >= 0) return index;
    }
    return 0;
  }

  int _studioStartIndex(List<String> ids) {
    final preferred = Pref.defaultHomePageIndex;
    for (final bar in navigationBars) {
      if (bar.index == preferred && ids.contains(bar.name)) {
        return navigationBars.indexOf(bar);
      }
    }
    for (final id in ids) {
      final index = navigationBars.indexWhere((bar) => bar.name == id);
      if (index >= 0) return index;
    }
    return 0;
  }

  void setNavBarConfig() {
    if (StudioLayout.mobile && !useDesktopNavigation) {
      // Stable slots preserve attached page controllers when switching layouts.
      navigationBars = usePhoneNavigation
          ? NavigationBarType.desktopValues
          : NavigationBarType.values;
      selectedIndex.value = _studioStartIndex(
        StudioLayout.current.resolvedItems(.sidebar),
      );
      return;
    }
    navigationBars = Pref.navigationBarsFor(desktop: useDesktopNavigation);
    selectedIndex.value = NavigationBarType.resolveStartIndex(
      navigationBars,
      Pref.defaultHomePageIndex,
    );
  }

  void checkDefaultSearch([bool shouldCheck = false]) {
    if (hasHome && homeController.enableSearchWord) {
      if (shouldCheck &&
          navigationBars[selectedIndex.value] != NavigationBarType.home) {
        return;
      }
      int now = DateTime.now().millisecondsSinceEpoch;
      if (now - homeController.lateCheckSearchAt >= _period) {
        homeController
          ..lateCheckSearchAt = now
          ..querySearchDefault();
      }
    }
  }

  void checkUnread([bool shouldCheck = false]) {
    if (accountService.isLogin.value &&
        hasHome &&
        msgBadgeMode != DynamicBadgeMode.hidden) {
      if (shouldCheck &&
          navigationBars[selectedIndex.value] != NavigationBarType.home) {
        return;
      }
      int now = DateTime.now().millisecondsSinceEpoch;
      if (now - lastCheckUnreadAt >= _period) {
        lastCheckUnreadAt = now;
        queryUnreadMsg();
      }
    }
  }

  int? _mineIndex;
  void toMinePage() {
    if (usePhoneNavigation) {
      drawerHostKey.currentState?.openDrawer();
      return;
    }
    _mineIndex ??= navigationBars.indexOf(NavigationBarType.mine);
    if (_mineIndex != -1) {
      setIndex(_mineIndex!);
    } else {
      MobilePageRoute.open<void>(
        const Material(
          child: ViewSafeArea(
            top: true,
            child: MinePage(showBackBtn: true),
          ),
        ),
      );
    }
  }

  int get bottomNavigationIndex =>
      selectedIndex.value + (showHomeSearchButton.value ? 1 : 0);

  void onBottomNavigationSelected(int value) {
    if (showHomeSearchButton.value) {
      if (value == 0) {
        Get.toNamed('/search');
        return;
      }
      value--;
    }
    setIndex(value);
  }

  void setIndex(int value) {
    if (usePhoneNavigation &&
        value == selectedIndex.value &&
        phonePages.hasClients &&
        phonePages.position.isScrollingNotifier.value) {
      return;
    }
    feedBack();

    final currentNav = navigationBars[value];
    if (value != selectedIndex.value) {
      selectedIndex.value = value;
      if (!useDesktopNavigation) {
        if (usePhoneNavigation) {
          unawaited(
            phonePages.select(value, animated: mainTabBarView && !reduceMotion),
          );
        } else if (mainTabBarView) {
          controller.animateTo(value);
        } else {
          controller.jumpToPage(value);
        }
      }
      if (currentNav == NavigationBarType.home) {
        checkDefaultSearch();
        checkUnread();
      } else if (currentNav == NavigationBarType.dynamics) {
        setDynCount();
      }
    } else {
      int now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastSelectTime < 500) {
        EasyThrottle.throttle(
          'topOrRefresh',
          const Duration(milliseconds: 500),
          () => switch (currentNav) {
            .home => homeController.showRefresh(),
            .dynamics => dynamicController.showRefresh(),
            .mine => null,
          },
        );
      } else {
        if (currentNav == NavigationBarType.home) {
          homeController.toTopOrRefresh();
        } else if (currentNav == NavigationBarType.dynamics) {
          dynamicController.toTopOrRefresh();
        }
      }
      _lastSelectTime = now;
    }
  }

  void setSearchBar() {
    if (hasHome) {
      homeController.showTopBar?.value = true;
    }
  }

  @override
  void onClose() {
    StudioLayout.listenable.removeListener(_syncStudioPage);
    _dynamicGeneration++;
    clearUnreadMsg();
    _homeSearchButtonSubscription?.cancel();
    barOffset?.close();
    controller?.dispose();
    super.onClose();
  }

  @override
  void onChangeAccount(bool isLogin) {
    clearUnreadMsg();
    if (isLogin) {
      queryUnreadMsg();
      getUnreadDynamic();
    } else {
      setDynCount();
    }
  }
}
