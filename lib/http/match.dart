import 'package:yuri/http/api.dart';
import 'package:yuri/http/init.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models_new/match/match_info/contest.dart';
import 'package:yuri/models_new/match/match_info/data.dart';

abstract final class MatchHttp {
  static Future<LoadingState<MatchContest?>> matchInfo(Object cid) async {
    final res = await Request().get(
      Api.matchInfo,
      queryParameters: {
        'cid': cid,
        'platform': 2,
      },
    );
    if (res.data['code'] == 0) {
      return Success(MatchInfoData.fromJson(res.data['data']).contest);
    } else {
      return Error(res.data['message']);
    }
  }
}
