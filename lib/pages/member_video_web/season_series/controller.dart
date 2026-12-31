import 'package:yuri/services/lua/lua_public_video.dart';
import 'package:yuri/services/lua/lua_content.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/member.dart';
import 'package:yuri/models/common/member/archive_sort_type_app.dart';
import 'package:yuri/models/common/member/web_ss_type.dart';
import 'package:yuri/models_new/member/season_web/archive.dart';
import 'package:yuri/models_new/member/season_web/data.dart';
import 'package:yuri/pages/member_video_web/base/controller.dart';
import 'package:get/get.dart';

class MemberSSWebCtr
    extends BaseVideoWebCtr<SeasonWebData, SeasonArchive, ArchiveSortTypeApp> {
  @override
  final Rx<ArchiveSortTypeApp> order = Rx(.desc);
  late final WebSsType _type;
  late final Object _id;

  @override
  void onInit() {
    final args = Get.arguments;
    _type = args['type'];
    _id = args['id'];
    super.onInit();
  }

  @override
  List<SeasonArchive>? getDataList(SeasonWebData response) {
    return response.archives;
  }

  @override
  bool customHandleResponse(
    bool isRefresh,
    Success<SeasonWebData> response,
  ) {
    if (isRefresh) {
      final data = response.response;
      if (data.page?.total case final total?) {
        count = total;
        totalPage = (total / ps).ceil();
      }
    }
    return false;
  }

  @override
  Future<LoadingState<SeasonWebData>> customGetData() {
    Future<LoadingState<SeasonWebData>> fetch(int n) =>
        MemberHttp.seasonSeriesWeb(
          type: _type,
          mid: mid,
          id: _id,
          ps: ps,
          pn: n,
          sort: order.value,
        );
    if (!LuaContent.has('space')) return fetch(page);
    final generation = requestGeneration;
    return LuaPublicVideo.page<SeasonWebData, SeasonArchive>(
      source: 'space',
      first: page,
      fetch: fetch,
      rows: (data) => data.archives,
      replace: (data, items) => data..archives = items,
      current: () => !isClosed && generation == requestGeneration,
      consumed: consumeFilteredPage,
      spaceId: int.tryParse(mid.toString()),
      hasMore: (data, n) => n * ps < (data.page?.total ?? 0),
    );
  }
}
