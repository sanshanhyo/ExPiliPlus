import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show FoldCard, MainListReply, MixedCard, ReplyInfo;
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/pages/common/reply/reply_controller.dart';
import 'package:collection/collection.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

mixin BaseReplyFoldMixin<R> on ReplyController<R> {
  FoldCard? foldCard;

  Set<Int64>? get receivedFoldRootIds => null;

  void getFoldCard(List<MixedCard> mixedCards) {
    if (mixedCards.isNotEmpty) {
      foldCard = mixedCards.firstWhereOrNull((e) => e.type == .FOLD)?.fold;
    }
  }

  Future<void> loadFoldList({bool toast = true}) async {
    final fold = foldCard;
    if (isLoading || fold == null) return;
    isLoading = true;
    final isCurrent = captureReplyRequest();
    final generation = requestGeneration;
    try {
      final roots = receivedFoldRootIds == null ? null : <Int64>{};
      final res = await ReplyGrpc.foldList(
        receivedRootIds: roots,
        oid: oid,
        isCurrent: isCurrent,
        type: replyType,
        scanAi: scanAiComments,
        nested: aiRepliesAreNested,
        pagination: fold.foldPagination,
      );
      if (!isCurrent()) {
        return;
      }
      if (res case Success(:final response)) {
        if (roots != null) receivedFoldRootIds?.addAll(roots);
        foldCard = null;
        count.value += response.replies.length;
        loadingState
          ..value.data!.addAll(response.replies)
          ..refresh();
        if (toast && response.hasTitle()) {
          SmartDialog.showToast(response.title);
        }
      } else {
        res.toast();
      }
    } catch (e) {
      if (!isCurrent()) {
        return;
      }
      if (kDebugMode) rethrow;
      SmartDialog.showToast(e.toString());
    } finally {
      if (generation == requestGeneration) isLoading = false;
    }
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<R> response) {
    if (isRefresh) foldCard = null;
    return super.customHandleResponse(isRefresh, response);
  }
}

mixin ReplyFoldMixin on BaseReplyFoldMixin<MainListReply> {
  @override
  List<ReplyInfo>? getDataList(MainListReply response) {
    getFoldCard(response.mixedCards);
    return response.replies;
  }
}
