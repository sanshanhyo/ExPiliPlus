import 'package:yuri/http/dynamics.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models_new/dynamic/dyn_topic_top/topic_item.dart';
import 'package:yuri/pages/common/common_list_controller.dart';

class DynTopicRcmdController
    extends CommonListController<List<TopicItem>?, TopicItem> {
  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  Future<LoadingState<List<TopicItem>?>> customGetData() =>
      DynamicsHttp.dynTopicRcmd();
}
