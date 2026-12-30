import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/http/live.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models_new/live/live_info_by_user/shield_user_list.dart';
import 'package:yuri/pages/live_room/controller.dart';
import 'package:get/get.dart';
import 'package:yuri/models/common/live/live_dm_silent_type.dart';
import 'package:material_ui/material_ui.dart';

class LiveDmBlockController extends GetxController
    with GetSingleTickerProviderStateMixin {
  LiveDmBlockController([LiveRoomController? room]) {
    final args = room ?? Get.arguments;
    if (args is LiveRoomController) _controller = args;
    roomId = _controller?.roomId.toString() ?? Get.parameters['roomId']!;
  }

  late final String roomId;
  LiveRoomController? _controller;
  bool _isLoaded = false;

  @override
  void onInit() {
    super.onInit();
    tabController = AppTabController(length: 2, vsync: this);
    queryData();
  }

  late final TabController tabController;

  int? oldLevel;
  final RxInt level = 0.obs;
  final RxInt rank = 0.obs;
  final RxInt verify = 0.obs;
  final RxBool isEnable = false.obs;

  final RxList<String> keywordList = <String>[].obs;
  final RxList<ShieldUserList> shieldUserList = <ShieldUserList>[].obs;

  void updateValue() {
    isEnable.value = level.value != 0 || rank.value != 0 || verify.value != 0;
  }

  Future<void> queryData() async {
    final res = await LiveHttp.getLiveInfoByUser(roomId);
    if (res case Success(:final response)) {
      _isLoaded = true;
      final shieldInfo = response.shieldInfo;
      final shieldRules = shieldInfo?.shieldRules;
      level.value = shieldRules?.level ?? 0;
      rank.value = shieldRules?.rank ?? 0;
      verify.value = shieldRules?.verify ?? 0;
      updateValue();
      if (shieldInfo == null) return;
      if (shieldInfo.keywordList case final list? when list.isNotEmpty) {
        keywordList.addAll(list);
      }
      if (shieldInfo.shieldUserList case final list? when list.isNotEmpty) {
        shieldUserList.addAll(list);
      }
    } else {
      res.toast();
    }
  }

  Future<bool> setSilent(
    LiveDmSilentType type,
    int level, {
    VoidCallback? onError,
  }) async {
    final res = await LiveHttp.liveSetSilent(type: type.name, level: level);
    if (res.isSuccess) {
      switch (type) {
        case LiveDmSilentType.level:
          this.level.value = level;
        case LiveDmSilentType.rank:
          rank.value = level;
        case LiveDmSilentType.verify:
          verify.value = level;
      }
      updateValue();
      return true;
    } else {
      onError?.call();
      res.toast();
      return false;
    }
  }

  Future<void> setEnable(bool enable) async {
    if (enable == isEnable.value) {
      return;
    }
    final futures = enable
        ? [
            setSilent(LiveDmSilentType.rank, 1),
            setSilent(LiveDmSilentType.verify, 1),
          ]
        : [
            for (final e in LiveDmSilentType.values) setSilent(e, 0),
          ];
    final res = await Future.wait(futures);
    if (enable) {
      if (res.any((e) => e)) {
        isEnable.value = true;
      }
    } else {
      if (res.every((e) => e)) {
        isEnable.value = false;
      }
    }
  }

  void _updateLiveRoomRules() {
    if (_isLoaded && _controller != null) {
      _controller!.updateBlockRules(
        keywordList.rawValue,
        shieldUserList.map((e) => e.uid),
      );
    }
  }

  Future<void> addShieldKeyword(bool isKeyword, String value) async {
    if (isKeyword) {
      final res = await LiveHttp.addShieldKeyword(keyword: value);
      if (res.isSuccess) {
        keywordList.insert(0, value);
      } else {
        res.toast();
      }
    } else {
      final res = await LiveHttp.liveShieldUser(
        uid: value,
        roomid: roomId,
        type: 1,
      );
      if (res case Success(:final response)) {
        shieldUserList.insert(0, response);
      } else {
        res.toast();
      }
    }
  }

  Future<void> replaceKeyword(String old, String next) async {
    if (isClosed || !keywordList.contains(old) || keywordList.contains(next)) {
      return;
    }
    await addShieldKeyword(true, next);
    if (!isClosed && keywordList.contains(next)) await removeItem(old);
  }

  Future<void> removeItem(Object item) async {
    if (isClosed) return;
    final index = item is ShieldUserList
        ? shieldUserList.indexOf(item)
        : keywordList.indexOf(item as String);
    if (index >= 0) await onRemove(index, item);
  }

  Future<void> onRemove(int index, Object item) async {
    assert(item is ShieldUserList || item is String);
    if (item is ShieldUserList) {
      final res = await LiveHttp.liveShieldUser(
        uid: item.uid,
        roomid: roomId,
        type: 0,
      );
      if (res.isSuccess) {
        shieldUserList.removeWhere((user) => user.uid == item.uid);
      } else {
        res.toast();
      }
    } else {
      final res = await LiveHttp.delShieldKeyword(keyword: item as String);
      if (res.isSuccess) {
        keywordList.remove(item);
      } else {
        res.toast();
      }
    }
  }

  @override
  void onClose() {
    _updateLiveRoomRules();
    tabController.dispose();
    super.onClose();
  }
}
