import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/models_new/live/live_area_list/area_item.dart';
import 'package:yuri/common/widgets/pair.dart';
import 'package:yuri/http/live.dart';
import 'package:yuri/services/lua/lua_discovery.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models_new/live/live_feed_index/card_data_list_item.dart';
import 'package:yuri/models_new/live/live_feed_index/card_list.dart';
import 'package:yuri/models_new/live/live_feed_index/data.dart';
import 'package:yuri/models_new/live/live_second_list/data.dart';
import 'package:yuri/models_new/live/live_second_list/tag.dart';
import 'package:yuri/pages/common/common_controller.dart';
import 'package:yuri/pages/common/common_list_controller.dart';
import 'package:yuri/services/account_service.dart';
import 'package:yuri/utils/extension/scroll_controller_ext.dart';
import 'package:flutter/widgets.dart' show ScrollController;
import 'package:get/get.dart';

class LiveController extends CommonListController
    with AccountMixin, RefreshImplMixin, LuaDiscoveryPaging {
  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  int? count;
  final featured = Rx<List<CardLiveItem>>(const []);
  final subAreas = Rx<List<AreaItem>>(const []);
  final areaBusy = false.obs;
  int accountEpoch = 0;
  int _topEpoch = 0;
  int _queryEpoch = 0;
  final _areaCache = <int, List<AreaItem>>{};
  final _pendingAreas = <int, Future<List<AreaItem>>>{};
  final _seenRooms = <int>{};

  Future<List<AreaItem>> _fetchAreas(int id) async {
    try {
      final result = await LiveHttp.liveRoomAreaList(parentid: id);
      if (result case Success(:final response?)) {
        return response
            .where((a) => (int.tryParse('${a.id}') ?? 0) > 0 && a.name != null)
            .toList();
      }
    } catch (_) {
      // Recommendations and sort tags remain functional without subcategories.
    }
    return const [];
  }

  Future<void> _loadAreas(int? id) async {
    subAreas.value = const [];
    if (id == null || id <= 0) return;
    if (_areaCache[id] case final cached?) {
      subAreas.value = cached;
      return;
    }
    final epoch = accountEpoch;
    final items = await _pendingAreas.putIfAbsent(id, () => _fetchAreas(id));
    if (isClosed || epoch != accountEpoch) return;
    _pendingAreas.remove(id);
    if (items.isNotEmpty) _areaCache[id] = items;
    if (parentAreaId == id) subAreas.value = items;
  }

  void selectSubArea(int id) {
    if (areaId == id) return;
    areaId = id;
    sortType = null;
    tagIndex.value = 0;
    newTags = null;
    _onSelectAreaTag();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    final epoch = isRefresh ? ++_queryEpoch : _queryEpoch;
    await super.queryData(isRefresh);
    if (!isClosed && epoch == _queryEpoch && isRefresh) {
      areaBusy.value = false;
    }
  }

  // area
  int? areaId;
  String? sortType;
  int? parentAreaId;
  final RxInt areaIndex = 0.obs;

  // tag
  final RxInt tagIndex = 0.obs;
  List<LiveSecondTag>? newTags;

  double _topHeight = 0.0;
  void onTopHeightChanged(double value) {
    _topHeight = value;
  }

  final Rx<Pair<LiveCardList?, LiveCardList?>> topState =
      Pair<LiveCardList?, LiveCardList?>(first: null, second: null).obs;

  final followController = ScrollController();

  bool showFirstFrame = false;

  @override
  void checkIsEnd(int length) {
    if (count != null && serverLength(length) >= count!) {
      isEnd = true;
    }
  }

  @override
  List? getDataList(response) {
    if (!PlatformUtils.isDesktop) {
      if (response is LiveIndexData && response.hasMore == 0) isEnd = true;
      return discoveryRows(response, response.cardList);
    }
    if (page == 1) _seenRooms.clear();
    final rooms = <CardLiveItem>[];
    for (final item in (response.cardList as List?) ?? const []) {
      final room = item is LiveCardList
          ? item.cardData?.smallCardV1
          : item as CardLiveItem?;
      final id = room?.roomid;
      if (room != null && id != null && id > 0 && _seenRooms.add(id)) {
        rooms.add(room);
      }
    }
    if (response is LiveIndexData) {
      if (response.hasMore == 0) isEnd = true;
      if (page == 1) featured.value = rooms.take(5).toList(growable: false);
    }
    return discoveryRows(response, rooms);
  }

  @override
  bool customHandleResponse(bool isRefresh, Success response) {
    if (isRefresh) {
      final res = response.response;
      if (res is LiveIndexData) {
        if (res.hasMore == 0) {
          isEnd = true;
        }
        topState.value = Pair(
          first: res.followItem,
          second: res.areaItem,
        );
      } else if (res is LiveSecondData) {
        count = res.count;
        newTags = res.newTags;
        if (sortType != null) {
          tagIndex.value =
              newTags?.indexWhere((e) => e.sortType == sortType) ?? -1;
        }
      }
    }
    return false;
  }

  @override
  Future<LoadingState> customGetData() {
    if (areaIndex.value != 0) {
      return LuaDiscovery.display(
        LiveHttp.liveSecondList(
          pn: page,
          areaId: areaId,
          parentAreaId: parentAreaId,
          sortType: sortType,
        ),
        'live',
      );
    }
    return LuaDiscovery.liveRail(
      LuaDiscovery.display(LiveHttp.liveFeedIndex(pn: page), 'live'),
    );
  }

  @override
  Future<void> onRefresh() {
    _topEpoch++;
    count = null;
    page = 1;
    isEnd = false;
    if (areaIndex.value != 0) {
      queryTop().whenComplete(_resetFollow);
      return queryData();
    }
    return queryData().whenComplete(_resetFollow);
  }

  void _resetFollow() {
    if (!isClosed && followController.positions.length == 1) {
      followController.jumpToTop();
    }
  }

  Future<void> queryTop() async {
    final epoch = _topEpoch;
    final LoadingState<LiveIndexData> res;
    try {
      res = await LuaDiscovery.liveRail(
        LiveHttp.liveFeedIndex(pn: 1, moduleSelect: true),
      );
    } catch (_) {
      return;
    }
    if (isClosed || epoch != _topEpoch) return;
    if (res case Success(:final response)) {
      final previous = topState.value.second?.cardData?.areaEntranceV3?.list;
      final selected = areaIndex.value - 1;
      final target =
          previous != null && selected >= 0 && selected < previous.length
          ? previous[selected].areaV2Id
          : areaId;
      final next =
          (response.areaItem?.cardData?.areaEntranceV3?.list?.indexWhere(
                (e) => e.areaV2Id == target && e.areaV2ParentId == parentAreaId,
              ) ??
              -2) +
          1;
      topState.value = Pair(
        first: response.followItem,
        second: next > 0 ? response.areaItem : topState.value.second,
      );
      if (next > 0) areaIndex.value = next;
    }
  }

  void onSelectArea(int index, CardLiveItem? cardLiveItem) {
    if (isLoading && !PlatformUtils.isDesktop) {
      return; // areaIndex conflict
    }
    if (index == areaIndex.value) {
      return;
    }
    tagIndex.value = 0;
    newTags = null;
    sortType = null;
    areaIndex.value = index;
    areaId = cardLiveItem?.areaV2Id;
    parentAreaId = cardLiveItem?.areaV2ParentId;
    if (PlatformUtils.isDesktop) _loadAreas(parentAreaId);

    _onSelectAreaTag();
  }

  void onSelectTag(int index, String? sortType) {
    if (isLoading && !PlatformUtils.isDesktop) {
      return;
    }
    tagIndex.value = index;
    this.sortType = sortType;

    _onSelectAreaTag();
  }

  void _onSelectAreaTag() {
    _topEpoch++;
    count = null;
    page = 1;
    isEnd = false;
    if (PlatformUtils.isDesktop) {
      areaBusy.value = true;
      _jumpToListTop();
      queryData();
    } else {
      queryData().whenComplete(_jumpToListTop);
    }
  }

  void _jumpToListTop() {
    if (!isClosed &&
        scrollController.positions.length == 1 &&
        scrollController.position.pixels > _topHeight) {
      scrollController.jumpTo(_topHeight);
    }
  }

  @override
  void onChangeAccount(bool isLogin) {
    if (PlatformUtils.isDesktop) {
      accountEpoch++;
      featured.value = const [];
      topState.value = Pair(first: null, second: null);
      areaIndex.value = tagIndex.value = 0;
      newTags = null;
      areaId = parentAreaId = null;
      sortType = null;
      subAreas.value = const [];
      _areaCache.clear();
      _pendingAreas.clear();
    }
    onReload();
  }

  @override
  void onClose() {
    followController.dispose();
    super.onClose();
  }
}
