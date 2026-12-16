import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/services/followed_uploader_filter.dart';
import 'package:fixnum/fixnum.dart';

/// Retains only the small amount of ancestry needed across paged reply trees.
/// Fetched reply objects stay untouched, so clearing the rule restores threads.
class FollowedUploaderReplyFilter {
  FollowedUploaderReplyFilter(this.filter, {this.maxReplies = 4096});

  final FollowedUploaderFilter filter;
  final int maxReplies;
  final _replies = <Int64, _ReplyAuthor>{};

  static int authorMid(ReplyInfo reply) {
    if (reply.mid > Int64.ZERO) return reply.mid.toInt();
    if (reply.member.mid > Int64.ZERO) return reply.member.mid.toInt();
    return reply.memberV2.basic.mid.toInt();
  }

  void register(Iterable<ReplyInfo> replies) {
    void add(ReplyInfo reply, Int64 inheritedParent) {
      if (reply.id > Int64.ZERO) {
        final previous = _replies.remove(reply.id);
        _replies[reply.id] = _ReplyAuthor(
          authorMid(reply) > 0 ? authorMid(reply) : previous?.mid ?? 0,
          reply.parent > Int64.ZERO
              ? reply.parent
              : inheritedParent > Int64.ZERO
              ? inheritedParent
              : previous?.parent ?? Int64.ZERO,
          reply.root,
          reply.dialog,
          previous?.preparedVersion,
        );
      }
      for (final child in reply.replies) {
        add(child, reply.id);
      }
    }

    for (final reply in replies) {
      add(reply, Int64.ZERO);
    }
    while (_replies.length > maxReplies) {
      _replies.remove(_replies.keys.first);
    }
  }

  Iterable<ReplyInfo> _flatten(Iterable<ReplyInfo> replies) sync* {
    for (final reply in replies) {
      yield reply;
      yield* _flatten(reply.replies);
    }
  }

  /// Prioritize roots before inline replies; a matched root hides its thread.
  Future<void> prepare(Iterable<ReplyInfo> replies) async {
    if (!filter.enabled) return;
    final version = filter.scopeVersion;
    final page = replies.toList(growable: false);
    register(page);
    final authors = {
      ...page.take(4).map(authorMid),
      ..._flatten(page.take(4)).map(authorMid),
      ...page.skip(4).map(authorMid),
    }.where((mid) => mid > 0).take(8).toList(growable: false);
    await filter.prepare(authors);
    if (version == filter.scopeVersion) {
      for (final reply in _flatten(page)) {
        if (authors.contains(authorMid(reply))) {
          _replies[reply.id]?.preparedVersion = version;
        }
      }
    }
  }

  /// A row prepared as part of its page must not wait a second time on mount.
  bool wasPrepared(ReplyInfo reply) =>
      _replies[reply.id]?.preparedVersion == filter.scopeVersion;

  Iterable<int> _lineageAuthors(ReplyInfo reply) sync* {
    final seen = <Int64>{};
    final pending = <Int64>[reply.id, reply.parent, reply.root, reply.dialog];
    while (pending.isNotEmpty) {
      final id = pending.removeLast();
      if (id <= Int64.ZERO || !seen.add(id)) continue;
      final node = _replies[id];
      if (node == null) continue;
      if (node.mid > 0) yield node.mid;
      pending.addAll([node.parent, node.root, node.dialog]);
    }
  }

  bool isHidden(ReplyInfo reply, {bool includeAuthor = true}) =>
      (includeAuthor && filter.isHidden(authorMid(reply))) ||
      _lineageAuthors(reply).any(filter.isHidden);

  bool dependsOnAuthor(ReplyInfo reply, int mid) =>
      authorMid(reply) == mid || _lineageAuthors(reply).contains(mid);

  Set<Int64> hiddenReplyIds(Iterable<ReplyInfo> replies) {
    if (!filter.enabled) return {};
    final page = replies.toList(growable: false);
    register(page);
    return {
      for (final reply in _flatten(page))
        if (reply.id > Int64.ZERO && isHidden(reply)) reply.id,
    };
  }
}

class _ReplyAuthor {
  _ReplyAuthor(
    this.mid,
    this.parent,
    this.root,
    this.dialog,
    this.preparedVersion,
  );

  final int mid;
  final Int64 parent;
  final Int64 root;
  final Int64 dialog;
  int? preparedVersion;
}
