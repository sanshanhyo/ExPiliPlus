import 'package:yuri/grpc/im.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models_new/msg/msgfeed_unread.dart';
import 'package:yuri/models/common/msg/msg_unread_type.dart';
import 'package:collection/collection.dart';

/// A failed category and a confirmed zero are different. Preserve a previous
/// badge only when no successfully polled category reports unread messages.
class MessageUnreadRepository {
  const MessageUnreadRepository();

  Future<({bool confirmed, String? text})> query(
    Set<MsgUnReadType> types, {
    required bool disableLikeMsg,
  }) async {
    final results = await Future.wait([
      _msgUnread(types),
      _msgFeedUnread(types, disableLikeMsg),
    ]);
    final count = results.nonNulls.sum;
    return (
      confirmed: count > 0 || !results.contains(null),
      text: count == 0
          ? null
          : count > 99
          ? '99+'
          : count.toString(),
    );
  }

  Future<int?> _msgUnread(Set<MsgUnReadType> types) async {
    if (!types.contains(MsgUnReadType.pm)) return 0;
    try {
      final res = await ImGrpc.getTotalUnread();
      if (res case Success(:final response)) {
        final unread = response.sessionSingleUnread;
        // Count actual conversations rather than flags announcing a push.
        // Keep the existing exclusion of intercepted-message counters.
        return [
          unread.followUnread.toInt(),
          unread.unfollowUnread.toInt(),
          unread.bizMsgFollowUnread.toInt(),
          unread.bizMsgUnfollowUnread.toInt(),
          (unread.hasCustomUnread()
                  ? unread.customUnread
                  : response.customUnread)
              .toInt(),
        ].where((count) => count > 0).sum;
      }
    } catch (_) {
      // A failed background poll cannot confirm that its category is empty.
    }
    return null;
  }

  Future<int?> _msgFeedUnread(
    Set<MsgUnReadType> types,
    bool disableLikeMsg,
  ) async {
    if (types.every((type) => type == MsgUnReadType.pm)) return 0;
    try {
      final res = await ImGrpc.getTotalUnread(unreadType: 2);
      if (res case Success(:final response)) {
        final unread = MsgFeedUnread.fromJson(response.msgFeedUnread.unread);
        return [
          if (types.contains(MsgUnReadType.reply)) unread.reply,
          if (types.contains(MsgUnReadType.at)) unread.at,
          if (types.contains(MsgUnReadType.like) && !disableLikeMsg)
            unread.like,
          if (types.contains(MsgUnReadType.sysMsg)) unread.sysMsg,
        ].where((count) => count > 0).sum;
      }
    } catch (_) {
      // Keep successful categories usable when one poll fails.
    }
    return null;
  }
}
