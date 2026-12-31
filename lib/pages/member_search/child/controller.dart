import 'package:yuri/services/lua/lua_discovery.dart';
import 'package:yuri/services/lua/lua_public_video.dart';
import 'package:yuri/services/lua/lua_content.dart';
import 'package:yuri/grpc/bilibili/app/interfaces/v1.pb.dart'
    show Arc, SearchArchiveReply;
import 'package:yuri/grpc/space.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/member.dart';
import 'package:yuri/models/common/member/search_type.dart';
import 'package:yuri/models/dynamics/result.dart';
import 'package:yuri/pages/common/common_list_controller.dart';
import 'package:yuri/pages/member_search/controller.dart';
import 'package:fixnum/fixnum.dart' show Int64;

class MemberSearchChildController extends CommonListController
    with LuaDiscoveryPaging {
  MemberSearchChildController(this.controller, this.searchType);

  final MemberSearchController controller;
  final MemberSearchType searchType;

  // archive
  late final _ps = Int64(20);
  late final _midInt64 = Int64(int.parse(controller.mid));

  // dynamic
  String? offset;

  @override
  void checkIsEnd(int length) {
    final count = controller.counts[searchType.index];
    if (count != -1 && serverLength(length) >= count) {
      isEnd = true;
    }
  }

  @override
  List? getDataList(response) {
    switch (searchType) {
      case MemberSearchType.archive:
        SearchArchiveReply data = response;
        controller.counts[searchType.index] = data.total.toInt();
        return data.archives;
      case MemberSearchType.dynamic:
        DynamicsDataModel data = response;
        offset = data.offset;
        if (data.hasMore == false) {
          isEnd = true;
        }
        controller.counts[searchType.index] = data.total ?? 0;
        return discoveryRows(data, data.items);
    }
  }

  @override
  Future<void> onRefresh() {
    offset = null;
    return super.onRefresh();
  }

  @override
  Future<LoadingState> customGetData() {
    if (searchType == MemberSearchType.archive && LuaContent.has('space')) {
      final generation = requestGeneration;
      return LuaPublicVideo.page<SearchArchiveReply, Arc>(
        source: 'space',
        first: page,
        fetch: (n) => SpaceGrpc.searchArchive(
          mid: _midInt64,
          pn: n,
          ps: _ps,
          keyword: controller.keyword,
        ),
        rows: (data) => data.archives,
        replace: (data, items) =>
            SearchArchiveReply(total: data.total, archives: items),
        current: () => !isClosed && generation == requestGeneration,
        consumed: consumeFilteredPage,
        spaceId: _midInt64.toInt(),
        hasMore: (data, n) => n * _ps.toInt() < data.total.toInt(),
      );
    }
    return switch (searchType) {
      MemberSearchType.archive => SpaceGrpc.searchArchive(
        mid: _midInt64,
        pn: page,
        ps: _ps,
        keyword: controller.keyword,
      ),
      MemberSearchType.dynamic => LuaDiscovery.display(
        MemberHttp.dynSearch(
          mid: controller.mid,
          pn: page,
          offset: offset ?? '',
          keyword: controller.keyword,
        ),
        'dynamics',
      ),
    };
  }
}
