import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/services/lua/lua_discovery.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/models_new/history/data.dart';
import 'package:yuri/models_new/history/list.dart';
import 'package:yuri/models_new/history/tab.dart';
import 'package:yuri/pages/common/multi_select/multi_select_controller.dart';
import 'package:yuri/pages/history/base_controller.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/extension/scroll_controller_ext.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class HistoryController
    extends MultiSelectController<HistoryData, HistoryItemModel>
    with GetSingleTickerProviderStateMixin, LuaDiscoveryPaging {
  HistoryController(this.type, {this.initialTab});

  final String? initialTab;

  late final baseCtr = Get.put(HistoryBaseController());

  Account get account => baseCtr.account;

  final String? type;
  TabController? tabController;
  late RxList<HistoryTab> tabs = <HistoryTab>[].obs;

  int? max;
  int? viewAt;

  @override
  RxInt get rxCount => baseCtr.checkedCount;

  @override
  RxBool get enableMultiSelect => baseCtr.enableMultiSelect;

  @override
  void onInit() {
    super.onInit();
    historyStatus();
    queryData();
  }

  @override
  Future<void> onRefresh() {
    max = null;
    viewAt = null;
    return super.onRefresh();
  }

  @override
  List<HistoryItemModel>? getDataList(HistoryData response) {
    return discoveryRows(response, response.list);
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<HistoryData> response) {
    final data = response.response;
    final last = LuaDiscovery.historyTail(data);
    if (last == null) {
      isEnd = true;
      max = viewAt = null;
    } else {
      isEnd = false;
      max = last.history.oid;
      viewAt = last.viewAt;
    }

    if (isRefresh && type == null) {
      final tab = data.tab;
      if (tabs.isEmpty && tab != null && tab.isNotEmpty) {
        tabs.value = tab;
        tabController = AppTabController(
          initialIndex: initialTab == null
              ? 0
              : tab.indexWhere((item) => item.type == initialTab) + 1,
          length: tab.length + 1,
          vsync: this,
        );
      }
    }

    return false;
  }

  // 观看历史暂停状态
  Future<void> historyStatus() async {
    final res = await UserHttp.historyStatus(account: account);
    if (res case Success(:final response)) {
      baseCtr.pauseStatus.value = response;
      GStorage.localCache.put(LocalCacheKey.historyPause, response);
    } else {
      res.toast();
    }
  }

  // 删除某条历史记录
  void delHistory(HistoryItemModel item) {
    _onDelete({item});
  }

  // 删除已看历史记录
  void onDelViewedHistory() {
    final viewedList = loadingState.value.dataOrNull
        ?.where((e) => e.progress == -1)
        .toSet();
    if (viewedList != null && viewedList.isNotEmpty) {
      _onDelete(viewedList);
    } else {
      SmartDialog.showToast(Get.context!.l10n.historyNoWatchedItems);
    }
  }

  Future<void> _onDelete(Set<HistoryItemModel> removeList) async {
    final l10n = Get.context!.l10n;
    SmartDialog.showLoading(msg: l10n.commonLoading);
    final res = await UserHttp.delHistory(
      removeList
          .map((item) => '${item.history.business}_${item.kid}')
          .join(','),
      account: account,
    );
    SmartDialog.dismiss();
    if (res.isSuccess) {
      afterDelete(removeList);
      SmartDialog.showToast(l10n.commonDeleteSucceeded);
    } else {
      res.toast();
    }
  }

  // 删除选中的记录
  @override
  void onRemove() {
    final l10n = Get.context!.l10n;
    showConfirmDialog(
      actionType: ConfirmAction.delete,
      context: Get.context!,
      title: Text(l10n.commonNotice),
      content: Text(l10n.historyDeleteSelectedConfirm),
      onConfirm: () => _onDelete(allChecked.toSet()),
    );
  }

  @override
  Future<LoadingState<HistoryData>> customGetData() => LuaDiscovery.display(
    UserHttp.historyList(
      type: type ?? 'all',
      max: max,
      viewAt: viewAt,
      account: account,
    ),
    'history',
    historyAccount: account,
  );

  @override
  void onClose() {
    tabController?.dispose();
    super.onClose();
  }

  @override
  Future<void> onReload() {
    scrollController.jumpToTop();
    return super.onReload();
  }
}
