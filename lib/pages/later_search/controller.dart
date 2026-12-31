import 'package:yuri/services/lua/lua_discovery.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/models_new/later/data.dart';
import 'package:yuri/models_new/later/list.dart';
import 'package:yuri/pages/common/multi_select/base.dart';
import 'package:yuri/pages/common/search/common_search_controller.dart';
import 'package:yuri/pages/later/controller.dart' show BaseLaterController;
import 'package:get/get.dart';

class LaterSearchController
    extends CommonSearchController<LaterData, LaterItemModel>
    with
        CommonMultiSelectMixin<LaterItemModel>,
        DeleteItemMixin,
        BaseLaterController,
        LuaDiscoveryPaging {
  LaterSearchController({this.query});
  final ({int mid, int count})? query;
  dynamic mid;
  dynamic count;

  @override
  void onInit() {
    mid = query?.mid ?? Get.arguments['mid'];
    count = query?.count ?? Get.arguments['count'];
    super.onInit();
  }

  @override
  Future<LoadingState<LaterData>> customGetData() => LuaDiscovery.display(
    UserHttp.seeYouLater(
      page: page,
      keyword: editController.value.text,
    ),
    'watchLater',
  );

  @override
  List<LaterItemModel>? getDataList(LaterData response) {
    return discoveryRows(response, response.list);
  }
}
