import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/http/live.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models_new/live/live_area_list/area_item.dart';
import 'package:yuri/models_new/live/live_area_list/area_list.dart';
import 'package:yuri/pages/common/common_list_controller.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart' show TabController;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class LiveAreaController extends CommonListController<List<AreaList>?, AreaList>
    with GetSingleTickerProviderStateMixin {
  late final isLogin = Accounts.main.isLogin;

  late final isEditing = false.obs;
  late final favInfo = {};

  TabController? tabController;

  @override
  void onInit() {
    super.onInit();
    if (isLogin) {
      queryFavTags();
    }
    queryData();
  }

  @override
  Future<void> onRefresh() {
    if (isLogin) {
      queryFavTags();
    }
    return super.onRefresh();
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<List<AreaList>?> response) {
    assert(tabController == null);
    final length = response.response?.length;
    if (length != null && length != 0) {
      tabController = AppTabController(length: length, vsync: this);
    }
    return super.customHandleResponse(isRefresh, response);
  }

  Rx<LoadingState<List<AreaItem>>> favState =
      LoadingState<List<AreaItem>>.loading().obs;

  @override
  Future<LoadingState<List<AreaList>?>> customGetData() =>
      LiveHttp.liveAreaList();

  Future<void> queryFavTags() async {
    favState.value = await LiveHttp.getLiveFavTag();
  }

  Future<void> setFavTag() async {
    if (favState.value case Success(:final response)) {
      final res = await LiveHttp.setLiveFavTag(
        ids: response.map((e) => e.id).join(','),
      );
      if (res.isSuccess) {
        isEditing.toggle();
        SmartDialog.showToast(Get.context!.l10n.settingsSucceeded);
      } else {
        res.toast();
      }
    } else {
      isEditing.toggle();
    }
  }

  void onEdit() {
    if (isEditing.value) {
      setFavTag();
    } else {
      isEditing.toggle();
    }
  }

  @override
  void onClose() {
    tabController?.dispose();
    tabController = null;
    super.onClose();
  }
}
