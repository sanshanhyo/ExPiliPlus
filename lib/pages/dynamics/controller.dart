import 'dart:async';

import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/utils/global_data.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';

import 'package:yuri/http/dynamics.dart';
import 'package:yuri/services/lua/lua_discovery.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/dynamic/dynamics_type.dart';
import 'package:yuri/models/dynamics/up.dart';
import 'package:yuri/pages/common/common_data_controller.dart';
import 'package:yuri/pages/dynamics/desktop_controller.dart';
import 'package:yuri/pages/dynamics/follow_pagination.dart';
import 'package:yuri/pages/dynamics_tab/controller.dart';
import 'package:yuri/services/account_service.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/extension/scroll_controller_ext.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class DynamicsController
    extends CommonDataController<FollowUpModel, FollowUpModel>
    with GetSingleTickerProviderStateMixin, AccountMixin {
  late final TabController tabController;

  final Set<int> tempBannedMids = <int>{};

  Set<int> get bannedMids => {
    ...tempBannedMids,
    if (Pref.enablePermanentDynamicBlock) ...Pref.dynamicBannedMids,
  };

  late final _authors = FollowPagination(
    showAll: Pref.dynamicsShowAllFollowedUp,
  );
  bool get hasMoreAuthors => _authors.hasNext;
  late int hostMid = -1, currentMid = -1;
  late bool showLiveUp = Pref.expandDynLivePanel;

  late final waterfall = Pref.dynamicsWaterfallFlow.obs;
  late final largeAvatars = Pref.largeFeedAvatars.obs;
  StreamSubscription? _avatarChanges;
  StreamSubscription? _layoutChanges;
  void _syncLayout() {
    GlobalData().dynamicsWaterfallFlow = waterfall.value =
        Pref.dynamicsWaterfallFlow;
  }

  final upPanelPosition = Pref.upPanelPosition;
  bool get canUseAuthorWheel {
    if (!Pref.usesPhoneDrawer || upPanelPosition != .top) return false;
    final data = loadingState.value.dataOrNull;
    return data?.upList?.isNotEmpty == true ||
        data?.liveUsers?.items?.isNotEmpty == true;
  }

  DesktopDynamicsController? desktopFeedController;

  @override
  final AccountService accountService = Get.find<AccountService>();

  DynamicsTabController? get controller {
    if (PlatformUtils.isDesktop) return desktopFeedController;
    try {
      return Get.find<DynamicsTabController>(
        tag: DynamicsTabType.values[tabController.index].name,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  void onInit() {
    super.onInit();
    if (!PlatformUtils.isDesktop) {
      if (Pref.usesPhoneDrawer) {
        _avatarChanges = GStorage.setting
            .watch(key: SettingBoxKey.largeFeedAvatars)
            .listen((_) => largeAvatars.value = Pref.largeFeedAvatars);
      }
      _syncLayout();
      _layoutChanges = GStorage.setting
          .watch(key: SettingBoxKey.dynamicsWaterfallFlow)
          .listen((_) => _syncLayout());
    }
    tabController = AppTabController(
      vsync: this,
      length: DynamicsTabType.values.length,
      initialIndex:
          PlatformUtils.isDesktop ||
              (Pref.usesPhoneDrawer && upPanelPosition == .top)
          ? 0
          : Pref.defaultDynamicTypeIndex,
    );
    queryData();
  }

  void _jumpToTab(int mid) {
    tabController.index = mid == -1 ? 0 : 4;
  }

  void onSelectUp(int mid) {
    if (currentMid == mid) {
      _jumpToTab(mid);
      if (mid == -1) {
        singleRefresh();
      }
      controller?.onReload();
      return;
    }

    if (mid != -1) {
      hostMid = mid;
      try {
        Get.find<DynamicsTabController>(
          tag: DynamicsTabType.up.name,
        ).onReload();
      } catch (_) {}
    }

    currentMid = mid;
    _jumpToTab(mid);
  }

  void blockAuthorTemporarily(int mid) {
    if (tempBannedMids.add(mid)) desktopFeedController?.applyAuthorBlocks();
  }

  Future<void> setAuthorPermanentlyBlocked(
    int mid,
    bool blocked, {
    String name = '',
    String? face,
  }) async {
    await Pref.setDynamicAuthorPermanentlyBlocked(
      mid,
      blocked,
      name: name,
      face: face,
    );
    if (blocked) desktopFeedController?.applyAuthorBlocks();
  }

  void reloadDynamicTabs() {
    if (PlatformUtils.isDesktop) {
      if (desktopFeedController case final feed? when feed.selectedMid == -1) {
        feed
          ..applyAuthorBlocks()
          ..onReload();
      }
      return;
    }
    for (final type in DynamicsTabType.values) {
      if (type == .up) continue;
      if (Get.isRegistered<DynamicsTabController>(tag: type.name)) {
        Get.find<DynamicsTabController>(tag: type.name).onReload();
      }
    }
  }

  Future<void> singleRefresh() => super.onRefresh();

  @override
  Future<void> onRefresh() {
    singleRefresh();
    return controller?.onRefresh() ?? Future.value();
  }

  @override
  Future<void> showRefresh() {
    final controller = this.controller;
    if (controller != null) {
      singleRefresh();
      return controller.showRefresh();
    }
    return singleRefresh();
  }

  @override
  void animateToTop() {
    controller?.animateToTop();
    scrollController.animToTop();
  }

  @override
  void toTopOrRefresh() {
    final ctr = controller;
    if (ctr?.scrollController.hasClients == true) {
      if (ctr!.scrollController.position.pixels == 0) {
        if (scrollController.hasClients &&
            scrollController.position.pixels != 0) {
          scrollController.animToTop();
        }
        EasyThrottle.throttle(
          'topOrRefresh',
          const Duration(milliseconds: 500),
          showRefresh,
        );
      } else {
        animateToTop();
      }
    } else {
      super.toTopOrRefresh();
    }
  }

  @override
  void onClose() {
    _avatarChanges?.cancel();
    _layoutChanges?.cancel();
    tabController.dispose();
    super.onClose();
  }

  @override
  void onChangeAccount(bool isLogin) => onReload();

  @override
  Future<LoadingState<FollowUpModel>> customGetData() =>
      LuaDiscovery.display(_authorsPage(), 'following');

  Future<LoadingState<FollowUpModel>> _authorsPage() {
    if (_authors.offset == null) {
      return DynamicsHttp.followUp();
    }
    if (_authors.showAll) {
      return DynamicsHttp.followings(
        vmid: Accounts.main.mid,
        pn: _authors.page,
        orderType: 'attention',
        ps: 50,
      );
    } else {
      return DynamicsHttp.dynUpList(_authors.offset);
    }
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (isRefresh) {
      _authors.reset();
    } else if (!hasMoreAuthors) {
      return Future.value();
    }
    return super.queryData(isRefresh);
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<FollowUpModel> response) {
    final items = _authors.accept(response.response, first: isRefresh);
    if (isRefresh) {
      loadingState.value = response;
    } else {
      if (items.isNotEmpty) loadingState.value.data.addAllUpList(items);
      // Notify the rail of a completed empty or fully duplicated page too.
      loadingState.refresh();
    }
    return true;
  }
}
