import 'package:ex_piliplus/http/dynamics.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/msg.dart';
import 'package:ex_piliplus/models/common/dynamic/dynamics_type.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/pages/common/common_controller.dart';
import 'package:ex_piliplus/pages/common/common_list_controller.dart';
import 'package:ex_piliplus/pages/dynamics/controller.dart';
import 'package:ex_piliplus/pages/main/controller.dart';
import 'package:ex_piliplus/services/account_service.dart';
import 'package:ex_piliplus/utils/extension/scroll_controller_ext.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';

class DynamicsTabController
    extends CommonListController<DynamicsDataModel, DynamicItemModel>
    with AccountMixin, RefreshImplMixin {
  DynamicsTabController({required this.dynamicsType});
  final DynamicsTabType dynamicsType;

  String? offset;

  late final mainController = Get.find<MainController>();
  late final dynamicsController = Get.find<DynamicsController>();

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  Future<void> onRefresh() {
    if (dynamicsType == .all) {
      mainController.setDynCount();
    }
    offset = null;
    return super.onRefresh();
  }

  @override
  List<DynamicItemModel>? getDataList(DynamicsDataModel response) {
    offset = response.offset;
    return response.items;
  }

  @override
  Future<LoadingState<DynamicsDataModel>> customGetData() =>
      DynamicsHttp.followDynamic(
        offset: offset,
        type: dynamicsType,
        hostMid: dynamicsController.hostMid,
        bannedMids: dynamicsController.bannedMids,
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
