import 'package:yuri/services/lua/lua_public_video.dart';
import 'package:yuri/services/lua/lua_content.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/video.dart';
import 'package:yuri/models/model_hot_video_item.dart';
import 'package:yuri/models_new/popular/popular_precious/data.dart';
import 'package:yuri/pages/common/common_list_controller.dart';

class PopularPreciousController
    extends CommonListController<PopularPreciousData, HotVideoItemModel> {
  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  int? mediaId;

  @override
  List<HotVideoItemModel>? getDataList(PopularPreciousData response) {
    mediaId = response.mediaId;
    return response.list;
  }

  @override
  Future<LoadingState<PopularPreciousData>> customGetData() {
    Future<LoadingState<PopularPreciousData>> fetch(int n) =>
        VideoHttp.popularPrecious(page: n);
    if (!LuaContent.has('popular')) return fetch(page);
    final generation = requestGeneration;
    return LuaPublicVideo.page<PopularPreciousData, HotVideoItemModel>(
      source: 'popular',
      first: page,
      fetch: fetch,
      rows: (data) => data.list,
      replace: (data, items) => data..list = items,
      current: () => !isClosed && generation == requestGeneration,
      consumed: consumeFilteredPage,
    );
  }
}
