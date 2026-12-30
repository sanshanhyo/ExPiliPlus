import 'package:yuri/http/fan.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/video.dart';
import 'package:yuri/models_new/follow/data.dart';
import 'package:yuri/pages/follow_type/controller.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class FansController extends FollowTypeController {
  FansController(this.showName, {this.targetMid});
  final bool showName;
  final int? targetMid;
  late final bool isOwner;

  @override
  void init() {
    final Map? args = targetMid == null ? Get.arguments : null;
    final ownerMid = Accounts.main.mid;
    final int? mid = targetMid ?? args?['mid'];
    this.mid = mid ?? ownerMid;
    isOwner = ownerMid == this.mid;
    if (showName && !isOwner) {
      final String? name = args?['name'];
      this.name = RxnString(name);
      if (name == null) {
        queryUserName();
      }
    }
    queryData();
  }

  @override
  Future<LoadingState<FollowData>> customGetData() => FanHttp.fans(
    vmid: mid,
    pn: page,
    orderType: 'attention',
  );

  Future<void> onRemoveFan(int mid) async {
    final res = await VideoHttp.relationMod(
      mid: mid,
      act: 7,
      reSrc: 11,
    );
    if (isClosed) return;
    if (res.isSuccess) {
      if (total.value > 0) total.value--;
      loadingState
        ..value.dataOrNull?.removeWhere((item) => item.mid == mid)
        ..refresh();
      SmartDialog.showToast(Get.context!.l10n.followFollowerRemoved);
    } else {
      res.toast();
    }
  }
}
