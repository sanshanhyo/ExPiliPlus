import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show FoldCard, MainListReply, MixedCard, ReplyInfo;
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/pages/common/reply/reply_controller.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

mixin BaseReplyFoldMixin<R> on ReplyController<R> {
  FoldCard? foldCard;

  void getFoldCard(List<MixedCard> mixedCards) {
    if (mixedCards.isNotEmpty) {
      foldCard = mixedCards.firstWhereOrNull((e) => e.type == .FOLD)?.fold;
    }
  }

  Future<void> loadFoldList({bool toast = true}) async {
    if (isLoading) return;
    isLoading = true;
    final generation = requestGeneration;
    try {
      final res = await ReplyGrpc.foldList(
        oid: oid,
        type: replyType,
        scanAi: scanAiComments,
        nested: aiRepliesAreNested,
        pagination: foldCard!.foldPagination,
      );
      if (isClosed || generation != requestGeneration) return;
      if (res case Success(:final response)) {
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
      if (isClosed || generation != requestGeneration) return;
      if (kDebugMode) rethrow;
      SmartDialog.showToast(e.toString());
    } finally {
      if (generation == requestGeneration) isLoading = false;
    }
  }

  @override
  Future<void> onRefresh() {
    foldCard = null;
    return super.onRefresh();
  }
}

mixin ReplyFoldMixin on BaseReplyFoldMixin<MainListReply> {
  @override
  List<ReplyInfo>? getDataList(MainListReply response) {
    getFoldCard(response.mixedCards);
    return response.replies;
  }
}
