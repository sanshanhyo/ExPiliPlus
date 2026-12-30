import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/http/fav.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/models_new/sub/sub/data.dart';
import 'package:yuri/models_new/sub/sub/list.dart';
import 'package:yuri/pages/common/common_list_controller.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class SubController extends CommonListController<SubData, SubItemModel> {
  late final account = Accounts.main;

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (!account.isLogin) {
      loadingState.value = Error(Get.context!.l10n.accountPleaseSignIn);
      return Future.syncValue(null);
    }
    return super.queryData(isRefresh);
  }

  // 取消订阅
  Future<void> cancelSub(SubItemModel subFolderItem) async {
    final context = Get.context!;
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context: context,
      title: Text(l10n.commonNotice),
      content: Text(l10n.subscriptionCancelConfirm),
    );
    if (!confirmed || isClosed || !identical(account, Accounts.main)) return;
    final id = subFolderItem.id;
    final type = subFolderItem.type;
    if (id == null || type == null) return;
    final res = await FavHttp.cancelSub(id: id, type: type);
    if (isClosed) return;
    if (res.isSuccess) {
      loadingState.value.dataOrNull?.removeWhere(
        (item) => item.id == id && item.type == type,
      );
      loadingState.refresh();
      SmartDialog.showToast(l10n.subscriptionCanceled);
    } else {
      res.toast();
    }
  }

  @override
  List<SubItemModel>? getDataList(SubData response) {
    if (response.hasMore == false) {
      isEnd = true;
    }
    return response.list;
  }

  @override
  Future<LoadingState<SubData>> customGetData() => UserHttp.userSubFolder(
    pn: page,
    ps: 20,
    mid: account.mid,
  );
}
