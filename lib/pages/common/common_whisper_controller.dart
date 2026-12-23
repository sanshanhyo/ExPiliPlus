import 'package:ex_piliplus/grpc/bilibili/app/im/v1.pb.dart'
    show SessionPageType, SessionId, Session;
import 'package:ex_piliplus/grpc/im.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/msg.dart';
import 'package:ex_piliplus/pages/common/common_list_controller.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

abstract class CommonWhisperController<R>
    extends CommonListController<R, Session> {
  SessionPageType get sessionPageType;

  Future<void> onRemove(int index, int talkerId) async {
    final res = await MsgHttp.removeMsg(talkerId);
    if (res.isSuccess) {
      if (isClosed) return;
      final list = loadingState.value.dataOrNull;
      if (list == null) return;
      // The inbox can refresh, reorder or filter while the request is pending.
      final current = list.indexWhere(
        (row) =>
            row.id.privateId.hasTalkerUid() &&
            row.id.privateId.talkerUid.toInt() == talkerId,
      );
      if (current < 0) return;
      list.removeAt(current);
      loadingState.refresh();
      SmartDialog.showToast(Get.context!.l10n.commonDeleteSucceeded);
    } else {
      res.toast();
    }
  }

  Future<void> onSetTop(
    Session item,
    int index,
    bool isTop,
    SessionId sessionId,
  ) async {
    final res = isTop
        ? await ImGrpc.unpinSession(sessionId: sessionId)
        : await ImGrpc.pinSession(sessionId: sessionId);

    if (res.isSuccess) {
      if (isClosed) return;
      final list = loadingState.value.dataOrNull;
      if (list == null) return;
      final current = list.indexWhere((row) => row.id == sessionId);
      if (current < 0) return;
      list[current].isPinned = !isTop;
      if (!isTop) {
        list.insert(0, list.removeAt(current));
      }
      loadingState.refresh();
      SmartDialog.showToast(
        isTop ? Get.context!.l10n.feedUnpinned : Get.context!.l10n.feedPinned,
      );
    } else {
      res.toast();
    }
  }

  Future<void> onSetMute(Session item, bool isMuted, Int64 talkerUid) async {
    final res = await MsgHttp.setMsgDnd(
      uid: Accounts.main.mid,
      setting: isMuted ? 0 : 1,
      dndUid: talkerUid,
    );
    if (res.isSuccess) {
      if (isClosed) return;
      final list = loadingState.value.dataOrNull;
      if (list == null) return;
      final current = list.indexWhere((row) => row.id == item.id);
      if (current < 0) return;
      list[current].isMuted = !isMuted;
      loadingState.refresh();
      SmartDialog.showToast(Get.context!.l10n.settingsSucceeded);
    } else {
      res.toast();
    }
  }

  Future<void> onClearUnread() async {
    final res = await ImGrpc.clearUnread(pageType: sessionPageType);
    if (res.isSuccess) {
      if (loadingState.value case Success(:final response)) {
        if (response != null && response.isNotEmpty) {
          for (final item in response) {
            if (item.hasUnread()) {
              item.clearUnread();
            }
          }
          loadingState.refresh();
        }
      }
      SmartDialog.showToast(Get.context!.l10n.messagesMarkedAsRead);
    } else {
      res.toast();
    }
  }

  Future<void> onDeleteList() async {
    final res = await ImGrpc.deleteSessionList(pageType: sessionPageType);
    if (res.isSuccess) {
      loadingState.value = const Success(null);
    } else {
      res.toast();
    }
  }
}
