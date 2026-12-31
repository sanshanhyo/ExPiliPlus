import 'package:yuri/http/live.dart';
import 'package:yuri/services/lua/lua_discovery.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models_new/live/live_follow/data.dart';
import 'package:yuri/models_new/live/live_follow/item.dart';
import 'package:yuri/pages/common/common_list_controller.dart';
import 'package:get/get.dart';

class LiveFollowController
    extends CommonListController<LiveFollowData, LiveFollowItem>
    with LuaDiscoveryPaging {
  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  final count = RxnInt();

  @override
  void checkIsEnd(int length) {
    final count = this.count.value;
    if (count != null && serverLength(length) >= count) {
      isEnd = true;
    }
  }

  @override
  List<LiveFollowItem>? getDataList(LiveFollowData response) {
    count.value = response.liveCount;
    return discoveryRows(response, response.list);
  }

  @override
  Future<LoadingState<LiveFollowData>> customGetData() =>
      LuaDiscovery.display(LiveHttp.liveFollow(page), 'following');
}
