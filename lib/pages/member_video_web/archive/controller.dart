import 'package:yuri/services/lua/lua_public_video.dart';
import 'package:yuri/services/lua/lua_content.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/member.dart';
import 'package:yuri/models/common/member/archive_order_type_web.dart';
import 'package:yuri/models_new/member/search_archive/data.dart';
import 'package:yuri/models_new/member/search_archive/slist.dart';
import 'package:yuri/models_new/member/search_archive/vlist.dart';
import 'package:yuri/pages/member_video_web/base/controller.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:get/get.dart';

class MemberVideoWebCtr
    extends
        BaseVideoWebCtr<
          SearchArchiveData,
          VListItemModel,
          ArchiveOrderTypeWeb
        > {
  int? _totalCount;
  @override
  final Rx<ArchiveOrderTypeWeb> order = Rx(.pubdate);

  int tid = 0;
  String? specialType;
  List<ListTag>? tags;

  @override
  List<VListItemModel>? getDataList(SearchArchiveData response) {
    return response.list?.vlist;
  }

  @override
  bool customHandleResponse(
    bool isRefresh,
    Success<SearchArchiveData> response,
  ) {
    if (isRefresh) {
      final data = response.response;
      if (data.page?.count case final count?) {
        if (tid == 0 && specialType == null) {
          _totalCount = count;
        }
        this.count = count;
        totalPage = (count / ps).ceil();
      }
      final tags = data.list?.tags;
      if (tags?.isNotEmpty ?? false) {
        this.tags = tags!
          ..insert(
            0,
            ListTag(
              tid: 0,
              name: Get.context!.l10n.commonAllTypes,
              count: _totalCount,
            ),
          );
      }
    }
    return false;
  }

  @override
  Future<LoadingState<SearchArchiveData>> customGetData() {
    Future<LoadingState<SearchArchiveData>> fetch(int n) =>
        MemberHttp.searchArchive(
          mid: mid,
          ps: ps,
          pn: n,
          order: order.value,
          tid: tid,
          specialType: specialType,
        );
    if (!LuaContent.has('space')) return fetch(page);
    final generation = requestGeneration;
    return LuaPublicVideo.page<SearchArchiveData, VListItemModel>(
      source: 'space',
      first: page,
      fetch: fetch,
      rows: (data) => data.list?.vlist,
      replace: (data, items) => data..list?.vlist = items,
      current: () => !isClosed && generation == requestGeneration,
      consumed: consumeFilteredPage,
      spaceId: int.tryParse(mid.toString()),
      hasMore: (data, n) => n * ps < (data.page?.count ?? 0),
    );
  }
}
