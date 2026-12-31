import 'package:yuri/http/dynamics.dart';
import 'package:yuri/services/lua/lua_discovery.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/member.dart';
import 'package:yuri/http/msg.dart';
import 'package:yuri/models/dynamics/result.dart';
import 'package:yuri/pages/common/common_list_controller.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class MemberDynamicsController
    extends CommonListController<DynamicsDataModel, DynamicItemModel>
    with LuaDiscoveryPaging {
  MemberDynamicsController(this.mid);
  int mid;
  String offset = '';

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  Future<void> onRefresh() {
    offset = '';
    return super.onRefresh();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (!isRefresh && (isEnd || offset == '-1')) {
      return Future.syncValue(null);
    }
    return super.queryData(isRefresh);
  }

  @override
  List<DynamicItemModel>? getDataList(DynamicsDataModel response) {
    if (LuaDiscovery.removed(response) > 0 &&
        (response.offset == offset || response.offset?.isNotEmpty != true)) {
      isEnd = true;
    }
    offset = response.offset?.isNotEmpty == true ? response.offset! : '-1';
    if (response.hasMore == false) {
      isEnd = true;
    }
    return discoveryRows(response, response.items);
  }

  @override
  Future<LoadingState<DynamicsDataModel>> customGetData() =>
      LuaDiscovery.display(
        MemberHttp.memberDynamic(
          offset: offset,
          mid: mid,
        ),
        'dynamics',
      );

  Future<void> onRemove(dynamic dynamicId) async {
    final res = await MsgHttp.removeDynamic(dynIdStr: dynamicId);
    if (res.isSuccess) {
      loadingState
        ..value.data!.removeWhere((item) => item.idStr == dynamicId)
        ..refresh();
      SmartDialog.showToast(Get.context!.l10n.commonDeleteSucceeded);
    } else {
      res.toast();
    }
  }

  Future<void> onSetTop(bool isTop, Object dynamicId) async {
    final res = await (isTop
        ? DynamicsHttp.rmTop(dynamicId: dynamicId)
        : DynamicsHttp.setTop(dynamicId: dynamicId));
    if (res.isSuccess) {
      List<DynamicItemModel> list = loadingState.value.data!;
      list[0].modules
        ..moduleTag = null
        ..moduleAuthor?.isTop = false;
      if (isTop) {
        loadingState.refresh();
        SmartDialog.showToast(Get.context!.l10n.feedUnpinned);
      } else {
        final item = list.firstWhere((item) => item.idStr == dynamicId);
        item.modules
          ..moduleTag = ModuleTag(text: Get.context!.l10n.commonPin)
          ..moduleAuthor?.isTop = true;
        list
          ..remove(item)
          ..insert(0, item);
        loadingState.refresh();
        SmartDialog.showToast(Get.context!.l10n.feedPinned);
      }
    } else {
      res.toast();
    }
  }
}
