import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter/foundation.dart';

/// Last conclusive visibility check. Absent entries are deliberately unlabelled.
enum ReplyVisibility { visible, restricted, missing }

abstract final class ReplyVisibilityStore {
  static final revision = ValueNotifier(0);

  static String? keyFor(ReplyInfo reply, int account) {
    if (account <= 0 || reply.mid.toInt() != account || reply.id.toInt() <= 0) {
      return null;
    }
    return 'replyVisibility/$account/${reply.type}/${reply.oid}/${reply.id}';
  }

  static ReplyVisibility? read(ReplyInfo reply, int account) {
    final key = keyFor(reply, account);
    if (key == null) return null;
    final stored = GStorage.localCache.get(key);
    return ReplyVisibility.values.where((s) => s.name == stored).firstOrNull;
  }

  static Future<void> remember(
    ReplyInfo reply,
    int account,
    ReplyVisibility status,
  ) async {
    final key = keyFor(reply, account);
    if (key == null ||
        GStorage.reply?.containsKey(reply.id.toString()) != true) {
      return;
    }
    await GStorage.localCache.put(key, status.name);
    revision.value++;
  }

  static Future<void> forget(Iterable<ReplyInfo> records) async {
    final keys = records
        .map((r) => keyFor(r, r.mid.toInt()))
        .whereType<String>()
        .toList();
    if (keys.isNotEmpty) await GStorage.localCache.deleteAll(keys);
  }
}
