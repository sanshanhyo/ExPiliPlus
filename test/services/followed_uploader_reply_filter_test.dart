import 'dart:async';

import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/services/followed_uploader_filter.dart';
import 'package:ex_piliplus/services/followed_uploader_reply_filter.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';

ReplyInfo reply(
  int id,
  int mid, {
  int parent = 0,
  int root = 0,
  int dialog = 0,
  List<ReplyInfo> replies = const [],
}) => ReplyInfo(
  id: Int64(id),
  mid: Int64(mid),
  parent: Int64(parent),
  root: Int64(root),
  dialog: Int64(dialog),
  replies: replies,
);

void main() {
  late FollowedUploaderFilter authors;
  late FollowedUploaderReplyFilter replies;
  late Set<int> targets;
  final account = Object();

  setUp(() {
    targets = {42};
    authors = FollowedUploaderFilter(
      scope: () => FollowedUploaderScope(account: account, targets: targets),
      fetch: (mid, _, _) async => VisibleFollowingPage(
        mid == 1 ? [42] : [],
        total: mid == 1 ? 1 : 0,
      ),
    );
    replies = FollowedUploaderReplyFilter(authors);
  });
  tearDown(() => authors.dispose());

  test(
    'a matched root hides every nested descendant without mutating data',
    () async {
      final root = reply(
        100,
        1,
        replies: [
          reply(101, 2, replies: [reply(102, 3)]),
          reply(103, 4),
        ],
      );
      await replies.prepare([root]);
      expect(replies.hiddenReplyIds([root]), {
        Int64(100),
        Int64(101),
        Int64(102),
        Int64(103),
      });
      expect(root.replies.length, 2);
      targets = {};
      authors.refresh();
      expect(replies.hiddenReplyIds([root]), isEmpty);
      expect(replies.isHidden(root.replies.first.replies.first), false);
    },
  );

  test(
    'flat parent links hide only the matched branch, including later pages',
    () async {
      final root = reply(100, 10);
      final matched = reply(101, 1, parent: 100, root: 100);
      final child = reply(102, 2, parent: 101, root: 100);
      final sibling = reply(103, 3, parent: 100, root: 100);
      await replies.prepare([root, matched, child, sibling]);
      expect(replies.hiddenReplyIds([root, matched, child, sibling]), {
        Int64(101),
        Int64(102),
      });
      final later = reply(104, 4, parent: 102, root: 100);
      replies.register([later]);
      expect(replies.isHidden(later), true);
      expect(replies.dependsOnAuthor(later, 1), true);
      expect(replies.isHidden(sibling), false);
      expect(replies.hiddenReplyIds([matched, matched, child]), {
        Int64(101),
        Int64(102),
      });
    },
  );

  test(
    'missing intermediate parents still inherit a known hidden root',
    () async {
      await replies.prepare([reply(100, 1)]);
      final orphan = reply(102, 2, parent: 999, root: 100);
      replies.register([orphan]);
      expect(replies.isHidden(orphan), true);
    },
  );

  test(
    'a paged dialog inherits its hidden dialog ancestor when parent is missing',
    () async {
      await replies.prepare([
        reply(100, 10),
        reply(101, 1, parent: 100, root: 100),
      ]);
      final descendant = reply(105, 2, parent: 999, root: 100, dialog: 101);
      replies.register([descendant]);
      expect(replies.isHidden(descendant), true);
    },
  );

  test(
    'cyclic malformed ancestry cannot loop or hide an unrelated reply',
    () async {
      final a = reply(100, 2, parent: 101);
      final b = reply(101, 3, parent: 100);
      await replies.prepare([a, b]);
      expect(replies.hiddenReplyIds([a, b]), isEmpty);
    },
  );

  test(
    'preparation prioritizes only a bounded first screen author set',
    () async {
      final called = <int>[];
      final completions = <Completer<VisibleFollowingPage?>>[];
      authors.dispose();
      authors = FollowedUploaderFilter(
        scope: () => FollowedUploaderScope(account: account, targets: targets),
        fetch: (mid, _, _) {
          called.add(mid);
          final result = Completer<VisibleFollowingPage?>();
          completions.add(result);
          return result.future;
        },
      );
      replies = FollowedUploaderReplyFilter(authors);
      final prepared = replies.prepare(
        List.generate(500, (i) => reply(i + 100, i + 1)),
      );
      expect(called, [1, 2]);
      for (var i = 0; i < 8; i++) {
        expect(completions.length, greaterThan(i));
        completions[i].complete(const VisibleFollowingPage([], total: 0));
        for (var turn = 0; turn < 4; turn++) {
          await Future<void>.delayed(Duration.zero);
        }
      }
      await prepared;
      expect(called, List.generate(8, (i) => i + 1));
    },
  );
}
