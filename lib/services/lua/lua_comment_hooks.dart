import 'dart:math' as math;

import 'package:fixnum/fixnum.dart';
import 'package:yuri/grpc/bilibili/main/community/reply/v1.pb.dart'
    show MainListReply, ReplyInfo;
import 'package:yuri/services/lua/lua_service.dart';

Map<String, Object?> luaComment(ReplyInfo reply) {
  final member = reply.member;
  final basic = reply.memberV2.basic;
  return {
    'text': String.fromCharCodes(reply.content.message.runes.take(512)),
    'author': String.fromCharCodes(
      (member.name.isEmpty ? basic.name : member.name).runes.take(80),
    ),
    'level': (member.hasLevel() ? member.level : basic.level).toInt(),
    'likes': reply.like.toInt(),
  };
}

/// Finish the entire page before mutating any reply. An expired request,
/// disabled plugin, bad mask or deadline must not corrupt a partial thread.
class LuaCommentFilter {
  LuaCommentFilter(this.host);
  static final instance = LuaCommentFilter(LuaService.instance);
  final LuaService host;
  static const _batch = 24;
  static const _budget = Duration(milliseconds: 650);

  Future<Set<ReplyInfo>> _hidden(
    Iterable<ReplyInfo> replies,
    bool Function()? current,
  ) async {
    final scripts = host.active('comments');
    if (scripts.isEmpty) return const {};
    final revision = host.revision;
    bool stale() => current?.call() == false || revision != host.revision;
    final clock = Stopwatch()..start();
    final hidden = Set<ReplyInfo>.identity();
    final inputs = replies.take(256).toList(growable: false);
    for (var i = 0; i < inputs.length; i += _batch) {
      final chunk = inputs.sublist(i, math.min(inputs.length, i + _batch));
      final payload = {'comments': chunk.map(luaComment).toList()};
      for (final script in scripts) {
        final remaining = _budget - clock.elapsed;
        if (remaining <= Duration.zero || stale()) return const {};
        final mask = await host
            .call(script.id, 'comments', payload)
            .timeout(remaining, onTimeout: () => null);
        if (stale() || mask == null) return const {};
        if (mask is! List ||
            mask.length != chunk.length ||
            mask.any((v) => v is! bool)) {
          return const {};
        }
        for (var j = 0; j < chunk.length; j++) {
          if (mask[j] == false) hidden.add(chunk[j]);
        }
      }
    }
    return hidden;
  }

  Future<void> main(MainListReply response, bool Function()? current) async {
    final roots = [
      if (response.hasUpTop()) response.upTop,
      ...response.replies,
    ];
    final revision = host.revision;
    final hidden = await _hidden(
      roots.expand((r) => [r, ...r.replies]),
      current,
    );
    if (hidden.isEmpty ||
        current?.call() == false ||
        revision != host.revision) {
      return;
    }
    if (response.hasUpTop() && hidden.contains(response.upTop)) {
      response.clearUpTop();
    }
    response.replies.removeWhere(hidden.contains);
    for (final root in roots) {
      root.replies.removeWhere(hidden.contains);
    }
  }

  Future<bool> replies(
    List<ReplyInfo> replies,
    bool Function()? current, {
    ReplyInfo? root,
    Map<Int64, ReplyInfo>? removed,
  }) async {
    final revision = host.revision;
    final hidden = await _hidden([?root, ...replies], current);
    if (hidden.isEmpty ||
        current?.call() == false ||
        revision != host.revision) {
      return false;
    }
    replies.removeWhere((reply) {
      if (!hidden.contains(reply)) return false;
      removed?[reply.id] = reply;
      return true;
    });
    return root != null && hidden.contains(root);
  }
}
