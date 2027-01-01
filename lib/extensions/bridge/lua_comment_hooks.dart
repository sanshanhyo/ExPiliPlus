import 'package:yuri/extensions/bridge/lua_media.dart';

import 'dart:math' as math;

import 'package:fixnum/fixnum.dart';
import 'package:yuri/grpc/bilibili/main/community/reply/v1.pb.dart'
    show MainListReply, ReplyInfo;
import 'package:yuri/extensions/bridge/lua_content.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/extensions/bridge/lua_text_resource.dart';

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
  bool get active =>
      host.hasHook('comments') ||
      LuaContent.has('comments', service: host) ||
      LuaContent.has('replies', service: host);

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
            .call(script.id, 'comments', payload, stillCurrent: () => !stale())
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

  static Map<String, Object?> _author(ReplyInfo row) {
    final member = row.member;
    final basic = row.memberV2.basic;
    final id = row.mid > Int64.ZERO
        ? row.mid
        : member.mid > Int64.ZERO
        ? member.mid
        : basic.mid;
    return LuaMedia.link(<String, Object?>{
      if (id > Int64.ZERO) 'id': id.toString(),
      'name': member.name.isNotEmpty ? member.name : basic.name,
      'level': (member.hasLevel() ? member.level : basic.level).toInt(),
    }, avatar: member.face.isNotEmpty ? member.face : basic.face);
  }

  static Map<String, Object?> _describe(
    ReplyInfo row,
    Map<String, Object?> resource,
    Map<Int64, ReplyInfo> byId,
    ReplyInfo? root,
    ReplyInfo? pinned,
  ) {
    final rootId = row.root > Int64.ZERO ? row.root : root?.id ?? Int64.ZERO;
    final parentId = row.parent > Int64.ZERO ? row.parent : rootId;
    final parent = byId[parentId];
    return LuaMedia.link(<String, Object?>{
      ...resource,
      'type': 'comment',
      'id': row.id.toString(),
      'author': _author(row),
      'text': row.content.message,
      if (row.ctime > Int64.ZERO) 'createdAt': row.ctime.toInt(),
      if (row.ctime > Int64.ZERO) 'publishedAt': row.ctime.toInt(),
      'stats': {'likes': row.like.toInt(), 'replies': row.count.toInt()},
      'isPinned': identical(row, pinned),
      if (rootId > Int64.ZERO) 'rootId': rootId.toString(),
      if (parentId > Int64.ZERO) 'parentId': parentId.toString(),
      if (parentId > Int64.ZERO)
        'parent': {
          'type': 'comment',
          'id': parentId.toString(),
          if (parent != null && parent.ctime > Int64.ZERO)
            'createdAt': parent.ctime.toInt(),
          if (parent != null)
            'author': _author(parent)
          else if (row.parentReplyMember.mid > Int64.ZERO)
            'author': {
              'id': row.parentReplyMember.mid.toString(),
              'name': row.parentReplyMember.name,
            },
        }
      else if (resource['resource'] != null)
        'parent': resource['resource'],
    }, images: row.content.pictures.map((p) => p.imgSrc));
  }

  // Submit previews as one page, not one process per parent. Rebuild only
  // the lists that own each reply so a new rank cannot cross threads.
  Future<void> main(
    MainListReply response,
    bool Function()? current, {
    LuaTextResource? resource,
  }) async {
    final pinned = response.hasUpTop() ? response.upTop : null;
    final roots = [?pinned, ...response.replies];
    final parents = Map<ReplyInfo, ReplyInfo>.identity();
    final revision = host.revision;
    final clock = Stopwatch()..start();
    bool valid() =>
        current?.call() != false &&
        revision == host.revision &&
        clock.elapsed < _budget;
    final hidden = await _hidden(
      roots.expand((r) => [r, ...r.replies]),
      current,
    );
    if (!valid()) return;
    final live = roots.where((r) => !hidden.contains(r)).toList();
    final fields = resource?.fields() ?? const <String, Object?>{};
    final ordered = await _select(
      live,
      'comments',
      valid,
      fields,
      clock: clock,
      pinned: pinned,
    );
    if (!valid()) return;
    final children = <ReplyInfo>[];
    for (final root in ordered) {
      for (final reply in root.replies) {
        if (hidden.contains(reply)) continue;
        parents[reply] = root;
        children.add(reply);
      }
    }
    final filtered = await _select(
      children,
      'replies',
      valid,
      fields,
      clock: clock,
      parents: parents,
    );
    if (!valid()) return;
    if (pinned != null && !ordered.any((r) => identical(r, pinned))) {
      response.clearUpTop();
    }
    response.replies
      ..clear()
      ..addAll(ordered.where((r) => !identical(r, pinned)));
    for (final root in ordered) {
      root.replies.clear();
    }
    for (final child in filtered) {
      parents[child]!.replies.add(child);
    }
  }

  Future<List<ReplyInfo>> _select(
    List<ReplyInfo> rows,
    String source,
    bool Function() valid,
    Map<String, Object?> resource, {
    ReplyInfo? pinned,
    ReplyInfo? root,
    Map<ReplyInfo, ReplyInfo>? parents,
    required Stopwatch clock,
    bool allowSort = true,
  }) async {
    if (!valid() || rows.isEmpty || !LuaContent.has(source, service: host)) {
      return rows;
    }
    final byId = {
      ?root?.id: root!,
      if (parents != null)
        for (final r in parents.values) r.id: r,
      for (final r in rows) r.id: r,
    };
    final selected = await LuaContent.process<ReplyInfo>(
      rows,
      service: host,
      source: source,
      allowSort: allowSort,
      timeout: _budget - clock.elapsed,
      stillCurrent: valid,
      describe: (r) =>
          _describe(r, resource, byId, parents?[r] ?? root, pinned),
    );
    if (!allowSort || source != 'replies' || identical(rows, selected)) {
      return selected;
    }
    // The flat reply viewer looks backwards to resolve a parent. A sort
    // may move a child before it. Emit available ancestors first, leaving
    // removed or previous-page ancestors to the existing placeholder logic.
    final live = Set<ReplyInfo>.identity()..addAll(selected);
    final result = <ReplyInfo>[];
    for (final row in selected) {
      if (!live.remove(row)) continue;
      final chain = [row];
      var parent = byId[row.parent];
      while (parent != null && live.remove(parent)) {
        chain.add(parent);
        parent = byId[parent.parent];
      }
      result.addAll(chain.reversed);
    }
    return result;
  }

  Future<bool> replies(
    List<ReplyInfo> replies,
    bool Function()? current, {
    ReplyInfo? root,
    Map<Int64, ReplyInfo>? removed,
    LuaTextResource? resource,
    bool nested = true,
    bool allowSort = true,
  }) async {
    final revision = host.revision;
    final clock = Stopwatch()..start();
    bool valid() =>
        current?.call() != false &&
        revision == host.revision &&
        clock.elapsed < _budget;
    final hidden = await _hidden([?root, ...replies], current);
    if (!valid()) return false;
    final fields = resource?.fields() ?? const <String, Object?>{};
    var hideRoot = root != null && hidden.contains(root);
    if (root != null && !hideRoot) {
      hideRoot = (await _select(
        [root],
        'comments',
        valid,
        fields,
        clock: clock,
      )).isEmpty;
      if (!valid()) return false;
    }
    final ordered = await _select(
      replies.where((r) => !hidden.contains(r)).toList(),
      nested ? 'replies' : 'comments',
      valid,
      fields,
      clock: clock,
      root: root,
      allowSort: allowSort,
    );
    if (!valid()) return false;
    if (removed != null) {
      final live = Set<ReplyInfo>.identity()..addAll(ordered);
      for (final row in replies) {
        if (!live.contains(row)) removed[row.id] = row;
      }
    }
    replies
      ..clear()
      ..addAll(ordered);
    return hideRoot;
  }
}
