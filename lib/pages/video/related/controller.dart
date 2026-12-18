import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models/model_hot_video_item.dart';
import 'package:ex_piliplus/pages/common/common_list_controller.dart';
import 'package:get/get.dart';

class RelatedController
    extends CommonListController<List<HotVideoItemModel>?, HotVideoItemModel> {
  RelatedController({
    this.autoQuery = true,
    String? initialBvid,
    bool desktop = false,
  }) : _bvid = initialBvid ?? Get.arguments['bvid'],
       _desktop = desktop;
  String _bvid;
  final bool autoQuery;
  bool _desktop;

  String get bvid => _bvid;
  set bvid(String value) {
    if (_bvid == value) return;
    _bvid = value;
    if (_desktop) loadingState.value = LoadingState.loading();
  }

  void bindDesktopVideo(String value) {
    _desktop = true;
    if (bvid != value) {
      bvid = value;
      queryData();
    } else if (loadingState.value is Loading && !isLoading) {
      queryData();
    }
  }

  @override
  void onInit() {
    super.onInit();
    if (autoQuery) {
      queryData();
    }
  }

  @override
  Future<LoadingState<List<HotVideoItemModel>?>> customGetData() async {
    // The same controller is used by auto-play and the related list.
    // Discard a response if the playing video changed during the request.
    while (true) {
      final requestedBvid = bvid;
      final result = await VideoHttp.relatedVideoList(bvid: requestedBvid);
      if (!_desktop || requestedBvid == bvid || isClosed) return result;
    }
  }
}
