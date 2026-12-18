import 'package:ex_piliplus/common/constants.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/grpc/bilibili/pagination.pb.dart';
import 'package:ex_piliplus/grpc/grpc_req.dart';
import 'package:ex_piliplus/grpc/url.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/services/ai_comment_scanner.dart';
import 'package:ex_piliplus/services/followed_uploader_comment_settings.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/global_data.dart';

import 'package:fixnum/fixnum.dart';

abstract final class ReplyGrpc {
  static bool antiGoodsReply = Pref.antiGoodsReply;
  static var blockAtOnlyReply = Pref.blockAtOnlyReply;
  static var blockReplyAtCount = Pref.blockReplyAtCount;
  static RegExp replyRegExp = RegExp(
    Pref.banWordForReply,
    caseSensitive: false,
  );
  static bool enableFilter = replyRegExp.pattern.isNotEmpty;
  static String _replyUsernameFilterList = Pref.replyUsernameFilterList;
  static List<String> _replyUsernameFilterTerms = _usernameTerms(
    _replyUsernameFilterList,
  );
  static int replyUidLengthLimit = Pref.replyUidLengthLimit;
  static int replyMinLevel = Pref.replyMinLevel;

  static String get replyUsernameFilterList => _replyUsernameFilterList;

  static set replyUsernameFilterList(String value) {
    _replyUsernameFilterList = value;
    _replyUsernameFilterTerms = _usernameTerms(value);
  }

  static List<String> _usernameTerms(String value) => value
      .split('|')
      .map((term) => term.trim().toLowerCase())
      .where((term) => term.isNotEmpty)
      .toList(growable: false);

  static bool needRemoveAuthorGrpc(ReplyInfo reply) {
    if (replyMinLevel > 0) {
      final level = reply.member.hasLevel()
          ? reply.member.level
          : reply.memberV2.basic.hasLevel()
          ? reply.memberV2.basic.level
          : null;
      if (level != null &&
          level >= Int64.ZERO &&
          level < Int64(replyMinLevel)) {
        return true;
      }
    }

    if (_replyUsernameFilterTerms.isNotEmpty) {
      final name = reply.member.name.isNotEmpty
          ? reply.member.name
          : reply.memberV2.basic.name;
      if (_replyUsernameFilterTerms.any(name.toLowerCase().contains)) {
        return true;
      }
    }

    final mid = authorMid(reply);
    return replyUidLengthLimit > 0 &&
        mid > 0 &&
        mid.toString().length > replyUidLengthLimit;
  }

  static int authorMid(ReplyInfo reply) {
    var mid = reply.mid;
    if (mid <= Int64.ZERO) mid = reply.member.mid;
    if (mid <= Int64.ZERO) mid = reply.memberV2.basic.mid;
    return mid.toInt();
  }

  // static Future replyInfo({required int rpid}) {
  //   return _request(
  //     GrpcUrl.replyInfo,
  //     ReplyInfoReq(rpid: Int64(rpid)),
  //     ReplyInfoReply.fromBuffer,
  //     onSuccess: (response) => response.reply,
  //   );
  // }

  static bool _hasGoods(Url url) =>
      url.hasExtra() &&
      (url.extra.goodsCmControl == Int64.ONE ||
          url.extra.hasGoodsItemId() ||
          url.extra.hasGoodsPrefetchedCache());

  // ref BiliRoamingX
  @pragma('vm:prefer-inline')
  static bool _needRemoveGoodGrpc(ReplyInfo reply) {
    return (reply.content.urls.isNotEmpty &&
            reply.content.urls.values.any(_hasGoods)) ||
        reply.content.message.contains(Constants.goodsUrlPrefix);
  }

  static bool _blockAtOnlyReply(ReplyInfo reply) {
    if (!blockAtOnlyReply) return false;

    final content = reply.content;
    final atNameToMid = content.atNameToMid;
    if (atNameToMid.isEmpty) return false;
    if (content.emotes.isNotEmpty || content.pictures.isNotEmpty) return false;

    final message = content.message;
    final length = message.length;

    int i = 0;

    if (reply.root != reply.parent) {
      i = message.indexOf(':') + 1;
      if (i <= 0) return false;
    }

    var hasAt = false;
    while (i < length) {
      var c = message.codeUnitAt(i);

      if (c case 0x20 /* ` ` */ || 0x0A /* `\n` */ ) {
        i++;
        continue;
      }

      if (c != 0x40 /* `@` */ ) return false;

      i++;
      final nameStart = i;

      while (i < length) {
        c = message.codeUnitAt(i);
        if (c case 0x20 || 0x40 || 0x0A) {
          break;
        }
        i++;
      }

      if (i == nameStart) return false;
      final name = message.substring(nameStart, i);
      if (!atNameToMid.containsKey(name)) return false;

      hasAt = true;
    }

    return hasAt;
  }

  static bool _blockReplyAtCount(ReplyInfo reply) {
    return blockReplyAtCount != null &&
        reply.content.atNameToMid.length >= blockReplyAtCount!;
  }

  static bool needRemoveGrpc(ReplyInfo reply) {
    return GlobalData().blackMids.contains(reply.mid.toInt()) ||
        needRemoveAuthorGrpc(reply) ||
        _blockReplyAtCount(reply) ||
        _blockAtOnlyReply(reply) ||
        (antiGoodsReply && _needRemoveGoodGrpc(reply)) ||
        (enableFilter && replyRegExp.hasMatch(reply.content.message));
  }

  static Future<LoadingState<MainListReply>> mainList({
    required int type,
    required int oid,
    Int64? rpid,
    required Mode mode,
    required String? offset,
    bool scanAi = false,
    Set<Int64>? receivedRootIds,
  }) async {
    var remainingRequests = 3;
    var pageOffset = offset;
    final visitedOffsets = <String>{};
    while (true) {
      visitedOffsets.add(pageOffset ?? '');
      final res = await GrpcReq.request(
        GrpcUrl.mainList,
        MainListReq(
          oid: Int64(oid),
          type: Int64(type),
          rpid: rpid,
          mode: mode,
          pagination: pageOffset == null
              ? null
              : FeedPagination(offset: pageOffset),
        ),
        MainListReply.fromBuffer,
      );
      remainingRequests--;
      if (res case Success(:final response)) {
        // Include refilled pages and pinned duplicates, but never count child
        // previews or estimate a hidden total from the server's comment count.
        if (receivedRootIds != null) {
          if (response.hasUpTop()) receivedRootIds.add(response.upTop.id);
          receivedRootIds.addAll(response.replies.map((reply) => reply.id));
        }
        // keyword filter
        if (response.hasUpTop()) {
          final topReply = response.upTop;
          if (needRemoveGrpc(topReply)) {
            response.clearUpTop();
          } else {
            topReply.replies.removeWhere(needRemoveGrpc);
          }
        }

        if (response.replies.isNotEmpty) {
          response.replies.removeWhere((item) {
            final hasMatch = needRemoveGrpc(item);
            if (!hasMatch && item.replies.isNotEmpty) {
              item.replies.removeWhere(needRemoveGrpc);
            }
            return hasMatch;
          });
        }

        final nextOffset = response.paginationReply.nextOffset;
        if (response.replies.isEmpty &&
            !response.hasUpTop() &&
            !response.cursor.isEnd &&
            nextOffset.isNotEmpty) {
          if (visitedOffsets.contains(nextOffset)) {
            response.cursor.isEnd = true;
          } else if (remainingRequests > 0) {
            pageOffset = nextOffset;
            continue;
          }
          // An advancing cursor survives the request cap for explicit loading
          // of the next batch. Repeated cursors are terminal to avoid loops.
        }
        if (scanAi) await AiCommentScanner.instance.filterMain(response);
        await FollowedUploaderCommentSettings.replyFilter.prepare([
          if (response.hasUpTop()) response.upTop,
          ...response.replies,
        ]);
      }
      return res;
    }
  }

  static Future<LoadingState<DetailListReply>> detailList({
    required int type,
    required int oid,
    required int root,
    required int rpid,
    required Mode mode,
    required String? offset,
    Map<Int64, ReplyInfo>? removed,
    bool scanAi = false,
    void Function(bool)? onAiRootHidden,
  }) async {
    final res = await GrpcReq.request(
      GrpcUrl.detailList,
      DetailListReq(
        oid: Int64(oid),
        type: Int64(type),
        root: Int64(root),
        rpid: Int64(rpid),
        scene: DetailListScene.REPLY,
        mode: mode,
        pagination: offset == null ? null : FeedPagination(offset: offset),
      ),
      DetailListReply.fromBuffer,
    );
    res.dataOrNull?.root.replies.removeWhere(
      removed == null
          ? needRemoveGrpc
          : (i) {
              final flag = needRemoveGrpc(i);
              if (flag) removed[i.id] = i;
              return flag;
            },
    );
    if (res.dataOrNull case final response?) {
      await FollowedUploaderCommentSettings.replyFilter.prepare([
        response.root,
      ]);
    }
    if (res.dataOrNull case final response? when scanAi) {
      final hidden = await AiCommentScanner.instance.filterDetail(
        response.root,
        removed: removed,
      );
      onAiRootHidden?.call(hidden);
    }
    return res;
  }

  static Future<LoadingState<FoldListResp>> foldList({
    required int type,
    required int oid,
    required FeedPagination pagination,
    bool scanAi = false,
    bool nested = false,
    Set<Int64>? receivedRootIds,
  }) async {
    final res = await GrpcReq.request(
      GrpcUrl.foldList,
      FoldListReq(
        oid: Int64(oid),
        type: Int64(type),
        pagination: pagination,
      ),
      FoldListResp.fromBuffer,
    );
    final responsePage = res.dataOrNull;
    if (receivedRootIds != null && responsePage != null) {
      receivedRootIds.addAll(responsePage.replies.map((reply) => reply.id));
    }
    res.dataOrNull?.replies.removeWhere(needRemoveGrpc);
    if (res.dataOrNull case final response?) {
      await FollowedUploaderCommentSettings.replyFilter.prepare(
        response.replies,
      );
    }
    if (res.dataOrNull case final response? when scanAi) {
      await AiCommentScanner.instance.filterReplies(
        response.replies,
        nested: nested,
      );
    }
    return res;
  }

  static Future<LoadingState<DialogListReply>> dialogList({
    required int type,
    required int oid,
    required int root,
    required int dialog,
    required String? offset,
    bool scanAi = false,
  }) async {
    final res = await GrpcReq.request(
      GrpcUrl.dialogList,
      DialogListReq(
        oid: Int64(oid),
        type: Int64(type),
        root: Int64(root),
        dialog: Int64(dialog),
        pagination: offset == null ? null : FeedPagination(offset: offset),
      ),
      DialogListReply.fromBuffer,
    );
    res.dataOrNull?.replies.removeWhere(needRemoveGrpc);
    if (res.dataOrNull case final response?) {
      await FollowedUploaderCommentSettings.replyFilter.prepare(
        response.replies,
      );
    }
    if (res.dataOrNull case final response? when scanAi) {
      await AiCommentScanner.instance.filterReplies(
        response.replies,
        nested: true,
      );
    }
    return res;
  }

  static Future<LoadingState<SearchItemReply>> searchItem({
    required int page,
    required SearchItemType itemType,
    required int oid,
    required int type,
    String? keyword,
  }) {
    return GrpcReq.request(
      GrpcUrl.searchItem,
      SearchItemReq(
        cursor: SearchItemCursorReq(
          next: Int64(page),
          itemType: itemType,
        ),
        oid: Int64(oid),
        type: Int64(type),
        keyword: keyword,
      ),
      SearchItemReply.fromBuffer,
    );
  }

  static Future<LoadingState<TranslateReplyResp>> translateReply({
    required Int64 type,
    required Int64 oid,
    required Int64 rpid,
  }) {
    return GrpcReq.request(
      GrpcUrl.translateReply,
      TranslateReplyReq(
        type: type,
        oid: oid,
        rpids: [rpid],
      ),
      TranslateReplyResp.fromBuffer,
    );
  }
}
