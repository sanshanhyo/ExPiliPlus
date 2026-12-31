import 'package:yuri/http/dynamics.dart';
import 'package:yuri/services/lua/lua_discovery.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/msg.dart';
import 'package:yuri/models/common/dynamic/dynamics_type.dart';
import 'package:yuri/models/dynamics/result.dart';
import 'package:yuri/pages/common/common_controller.dart';
import 'package:yuri/pages/common/common_list_controller.dart';
import 'package:yuri/services/account_service.dart';
import 'package:yuri/utils/extension/scroll_controller_ext.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';

class DynamicsTabController
    extends CommonListController<DynamicsDataModel, DynamicItemModel>
    with AccountMixin, RefreshImplMixin, LuaDiscoveryPaging {
  DynamicsTabController({
    required this.dynamicsType,
    required this.bannedMids,
    required this.clearUnread,
    this.hostMid,
  });

  final Set<int> Function() bannedMids;
  final void Function() clearUnread;
  final int Function()? hostMid;
  final DynamicsTabType dynamicsType;

  String? offset;

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  Future<void> onRefresh() {
    if (dynamicsType == .all) {
      clearUnread();
    }
    offset = null;
    return super.onRefresh();
  }

  @override
  List<DynamicItemModel>? getDataList(DynamicsDataModel response) {
    if (response.hasMore == false ||
        (LuaDiscovery.removed(response) > 0 &&
            (response.offset == null ||
                response.offset!.isEmpty ||
                response.offset == offset))) {
      isEnd = true;
    }
    offset = response.offset;
    return discoveryRows(response, response.items);
  }

  @override
  Future<LoadingState<DynamicsDataModel>> customGetData() =>
      LuaDiscovery.display(
        DynamicsHttp.followDynamic(
          offset: offset,
          type: dynamicsType,
          hostMid: hostMid?.call(),
          bannedMids: bannedMids(),
        ),
        'dynamics',
      );

  Future<void> onRemove(int index, dynamic dynamicId) async {
    final res = await MsgHttp.removeDynamic(dynIdStr: dynamicId);
    if (res.isSuccess) {
      loadingState
        ..value.data!.removeAt(index)
        ..refresh();
      SmartDialog.showToast(Get.context!.l10n.commonDeleteSucceeded);
    } else {
      res.toast();
    }
  }

  @override
  Future<void> onReload() {
    scrollController.jumpToTop();
    return super.onReload();
  }

  void onBlock(int index) {
    if (dynamicsType != .up) {
      final list = loadingState.value.data!;
      final target = list[index];
      final mid = target.modules.moduleAuthor?.mid;
      loadingState
        ..value.data!.removeWhere((item) {
          return mid == null
              ? identical(item, target)
              : item.modules.moduleAuthor?.mid == mid;
        })
        ..refresh();
    }
  }

  void onUnfold(DynamicItemModel item, int index) {
    try {
      final list = loadingState.value.data!;
      final ids = item.modules.moduleFold!.ids!;
      final flag = index + ids.length + 1;
      for (int i = index + 1; i < flag; i++) {
        list[i].visible = true;
      }
      item.modules.moduleFold = null;
      loadingState.refresh();
    } catch (_) {}
  }

  @override
  void onChangeAccount(bool isLogin) => onReload();
}
