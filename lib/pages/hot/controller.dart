import 'package:yuri/services/lua/lua_public_video.dart';
import 'package:yuri/services/lua/lua_content.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/video.dart';
import 'package:yuri/models/model_hot_video_item.dart';
import 'package:yuri/pages/common/common_controller.dart' show RefreshImplMixin;
import 'package:yuri/pages/common/common_list_controller.dart';

class HotController
    extends CommonListController<List<HotVideoItemModel>, HotVideoItemModel>
    with RefreshImplMixin {
  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  Future<LoadingState<List<HotVideoItemModel>>> customGetData() {
    Future<LoadingState<List<HotVideoItemModel>>> fetch(int n) =>
        VideoHttp.hotVideoList(pn: n, ps: 20);
    if (!LuaContent.has('popular')) return fetch(page);
    final generation = requestGeneration;
    return LuaPublicVideo.page<List<HotVideoItemModel>, HotVideoItemModel>(
      source: 'popular',
      first: page,
      fetch: fetch,
      rows: (data) => data,
      replace: (data, items) => items,
      current: () => !isClosed && generation == requestGeneration,
      consumed: consumeFilteredPage,
    );
  }
}
