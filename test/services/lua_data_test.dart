import 'dart:async';
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/grpc/bilibili/main/community/reply/v1.pb.dart'
    show Content, MainListReply, Member, ReplyInfo;
import 'package:yuri/services/lua/lua_comment_hooks.dart';
import 'package:yuri/services/lua/lua_library.dart';
import 'package:yuri/services/lua/lua_service.dart';

ReplyInfo _reply(int id, String text, [List<ReplyInfo> children = const []]) =>
    ReplyInfo(
      id: Int64(id),
      oid: Int64(1020),
      mid: Int64(5678),
      member: Member(mid: Int64(5678), name: 'viewer', level: Int64(5)),
      content: Content(message: text),
      replies: children,
      like: Int64(2),
    );

void main() {
  group('Private read-only projections', () {
    test(
      'only grants load and requests coalesce, cap at 20 and expire',
      () async {
        var now = DateTime.utc(2026);
        final calls = <String>[];
        final library = LuaLibrary.forTesting((name, current) async {
          calls.add(name);
          return [
            for (var i = 0; i < 42; i++) {'title': i},
          ];
        }, () => now);
        expect(await library.read(['network', 'video.read']), isEmpty);
        final values = await Future.wait([
          library.read(['history.read', 'history.read']),
          library.read(['following.read', 'history.read']),
        ]);
        expect(calls, ['history', 'following']);
        expect(values.first.keys, ['history']);
        expect(values.first['history'], hasLength(20));
        expect(values.last.keys, ['history', 'following']);
        now = now.add(const Duration(seconds: 60));
        await library.read(['history.read']);
        expect(calls, ['history', 'following', 'history']);
      },
    );

    test('switching account discards pending private data', () async {
      final pending = Completer<LuaLibraryRows>();
      var calls = 0;
      final library = LuaLibrary.forTesting((name, current) async {
        if (++calls == 1) return pending.future;
        return [
          {'title': 'new'},
        ];
      }, DateTime.now);
      final before = library.read(['favorites.read']);
      library.clear();
      pending.complete([
        {'title': 'old'},
      ]);
      expect(await before, isEmpty);
      expect((await library.read(['favorites.read']))['favorites'], [
        {'title': 'new'},
      ]);
      expect(calls, 2);
    });

    test(
      'network errors are private and cannot cause request storms',
      () async {
        var calls = 0;
        final library = LuaLibrary.forTesting((name, current) {
          calls++;
          throw StateError('private HTTP failure');
        }, DateTime.now);
        for (var i = 0; i < 5; i++) {
          expect(await library.read(['following.read']), {'following': []});
        }
        expect(calls, 1);
      },
    );
  });

  group('Comment hooks', () {
    late Directory dir;
    late LuaService host;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('yuri-comments-');
    });
    tearDown(() async {
      host.dispose();
      await dir.delete(recursive: true);
    });
    Future<LuaCommentFilter> setup(
      Future<Object?> Function(List) filter,
    ) async {
      host = LuaService.forTesting((source, hook, ctx) async {
        if (hook.isEmpty) {
          return {
            'id': 'test.mask',
            'name': 'test',
            'api': 1,
            'permissions': ['comment.read'],
            'hooks': ['comments'],
          };
        }
        return filter(ctx['comments'] as List);
      });
      await host.init(dir.path);
      await host.save('fixture');
      await host.setEnabled('test.mask', true, approved: true);
      return LuaCommentFilter(host);
    }

    test(
      'pinned, root, preview masks omit account and object identifiers',
      () async {
        final scanner = await setup((rows) async {
          for (final item in rows) {
            expect(
              (item as Map).keys,
              unorderedEquals(['text', 'author', 'likes', 'level']),
            );
            expect(item['author'], 'viewer');
            expect(item['likes'], 2);
          }
          return [for (final item in rows) item['text'] != 'hide'];
        });
        final page = MainListReply(
          upTop: _reply(1, 'hide'),
          replies: [
            _reply(2, 'keep', [_reply(3, 'hide'), _reply(4, 'keep')]),
            _reply(5, 'hide'),
          ],
        );
        await scanner.main(page, () => true);
        expect(page.hasUpTop(), isFalse);
        expect(page.replies.single.id, Int64(2));
        expect(page.replies.single.replies.single.id, Int64(4));
      },
    );

    test(
      'cancelled or malformed second batch never partially mutates',
      () async {
        var index = 0;
        final scanner = await setup((rows) async {
          expect(rows.length, lessThanOrEqualTo(24));
          if (++index == 2) return ['bad'];
          return List.filled(rows.length, false);
        });
        final data = [for (var i = 1; i <= 30; i++) _reply(i, 'hide')];
        await scanner.replies(data, () => true);
        expect(data.length, 30);
        index = 0;
        await scanner.replies(data, () => index == 0);
        expect(data.length, 30);
      },
    );

    test(
      'detail root can hide without losing tree parent information',
      () async {
        final scanner = await setup((rows) async => [false, false, true]);
        final removed = <Int64, ReplyInfo>{};
        final data = [_reply(3, 'hide'), _reply(4, 'keep')];
        final hidden = await scanner.replies(
          data,
          () => true,
          root: _reply(2, 'hide'),
          removed: removed,
        );
        expect(hidden, isTrue);
        expect(data.single.id, Int64(4));
        expect(removed.keys, [Int64(3)]);
      },
    );
  });
}
