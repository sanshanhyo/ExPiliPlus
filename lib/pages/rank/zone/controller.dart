import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/video.dart';
import 'package:yuri/pages/common/common_controller.dart'
    show RefreshImplMixin;
import 'package:yuri/pages/common/common_list_controller.dart';

class ZoneController extends CommonListController with RefreshImplMixin {
  ZoneController({this.rid, this.seasonType});

  int? rid;
  int? seasonType;

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  Future<LoadingState> customGetData() {
    if (rid != null) {
      return VideoHttp.getRankVideoList(rid!);
    }
    if (seasonType == 1) {
      return VideoHttp.pgcRankList(seasonType: seasonType!);
    }
    return VideoHttp.pgcSeasonRankList(seasonType: seasonType!);
  }
}
