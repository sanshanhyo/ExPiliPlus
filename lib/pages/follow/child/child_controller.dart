import 'package:yuri/utils/accounts.dart';
import 'package:yuri/http/follow.dart';
import 'package:yuri/services/lua/lua_discovery.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/member.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/models/common/follow_order_type.dart';
import 'package:yuri/models_new/follow/data.dart';
import 'package:yuri/models_new/follow/list.dart';
import 'package:yuri/pages/common/common_list_controller.dart';
import 'package:yuri/pages/follow/controller.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:get/get.dart';

class FollowChildController
    extends CommonListController<FollowData, FollowItemModel>
    with LuaDiscoveryPaging {
  FollowChildController(
    this.controller,
    this.mid,
    this.tagid, {
    this.useParentSort = false,
  });
  final FollowController? controller;
  final int? tagid;
  final int mid;
  final bool useParentSort;
  int? total;
  int? sharedTotal;

  late final loadSameFollow = controller?.isOwner == false;
  late final Rx<LoadingState<List<FollowItemModel>?>> sameState =
      LoadingState<List<FollowItemModel>?>.loading().obs;

  late final Rx<FollowOrderType> orderType = Pref.followOrderType.obs;

  void setOrderType(FollowOrderType type) {
    orderType.value = type;
    GStorage.setting.put(SettingBoxKey.followOrderType, type.index);
  }

  @override
  void onInit() {
    super.onInit();
    queryData();
    if (loadSameFollow) {
      _loadSameFollow();
    }
  }

  @override
  List<FollowItemModel>? getDataList(FollowData response) {
    total = response.total;
    return discoveryRows(response, response.list);
  }

  @override
  void checkIsEnd(int length) {
    if (total != null && serverLength(length) >= total!) {
      isEnd = true;
    }
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<FollowData> response) {
    if (controller != null) {
      try {
        if (controller!.isOwner &&
            tagid == null &&
            isRefresh &&
            controller!.followState.value.isSuccess) {
          controller!.tabs
            ..[0].count = response.response.total
            ..refresh();
        }
      } catch (_) {}
    }
    return false;
  }

  @override
  Future<LoadingState<FollowData>> customGetData() {
    final request = _fetch();
    return mid == Accounts.main.mid && controller != null
        ? LuaDiscovery.display(request, 'following')
        : request;
  }

  Future<LoadingState<FollowData>> _fetch() {
    final sort = useParentSort
        ? controller?.orderType.value ?? orderType.value
        : orderType.value;
    if (tagid != null) {
      return MemberHttp.followUpGroup(
        mid: mid,
        tagid: tagid,
        pn: page,
        orderType: useParentSort ? sort.type : '',
      );
    }

    return FollowHttp.followings(
      vmid: mid,
      pn: page,
      orderType: sort.type,
    );
  }

  Future<void> _loadSameFollow() async {
    final res = await UserHttp.sameFollowing(mid: mid);
    if (res case Success(:final response)) {
      sharedTotal = response.total;
      sameState.value = Success(response.list);
    }
  }
}
