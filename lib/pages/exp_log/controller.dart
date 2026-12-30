import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/models_new/coin_log/data.dart';
import 'package:yuri/models_new/coin_log/list.dart';
import 'package:yuri/pages/log_table/controller.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:get/get.dart';

class ExpLogController extends LogController<CoinLogData, CoinLogItem> {
  @override
  List<CoinLogItem>? getDataList(CoinLogData response) {
    return response.list;
  }

  @override
  Future<LoadingState<CoinLogData>> customGetData() => UserHttp.expLog();

  @override
  List<(int, String)> getFlexAndText(CoinLogItem item) {
    return [(2, item.time), (1, item.delta), (2, item.reason)];
  }

  @override
  CoinLogItem get header => CoinLogItem(
    time: Get.context!.l10n.commonTime,
    delta: Get.context!.l10n.logChange,
    reason: Get.context!.l10n.commonReason,
  );

  @override
  String get title => Get.context!.l10n.logExperienceHistory;
}
