import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:fixnum/fixnum.dart';
import 'package:get/get.dart';

/// Scoped to the current video. The original list and its pagination stay
/// intact, so turning off "Uploader only" immediately restores loaded threads.
class DesktopReplyFilters {
  final onlyUploader = false.obs;
  final received = <Int64>{};

  bool _matches(ReplyInfo item, Int64? upMid) =>
      !onlyUploader.value ||
      upMid == null ||
      upMid <= Int64.ZERO ||
      ReplyGrpc.authorMid(item) == upMid.toInt();

  List<ReplyInfo>? visible(List<ReplyInfo>? items, Int64? upMid) {
    if (!onlyUploader.value || items == null) return items;
    return items.where((item) => _matches(item, upMid)).toList(growable: false);
  }

  int hiddenCount(
    Iterable<ReplyInfo> loaded,
    Int64? upMid, {
    required bool Function(ReplyInfo) hiddenByFollowRule,
  }) {
    final hidden = {...received}..remove(Int64.ZERO);
    for (final item in loaded) {
      if (_matches(item, upMid) && !hiddenByFollowRule(item)) {
        hidden.remove(item.id);
      }
    }
    return hidden.length;
  }
}
