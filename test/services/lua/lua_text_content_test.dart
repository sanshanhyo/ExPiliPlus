import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/grpc/bilibili/community/service/dm/v1.pb.dart'
    show DanmakuElem;
import 'package:yuri/grpc/bilibili/main/community/reply/v1.pb.dart'
    show Content, MainListReply, ReplyInfo;
import 'package:yuri/models/model_owner.dart';
import 'package:yuri/models_new/video/video_detail/data.dart';
import 'package:yuri/services/lua/lua_comment_hooks.dart';
import 'package:yuri/services/lua/lua_content.dart';
import 'package:yuri/services/lua/lua_media_text.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/lua/lua_text_resource.dart';
import 'package:yuri/services/smart_skip/detector.dart';

const _video = LuaTextResource(
  type: 'video',
  id: 81,
  bvid: 'BV81',
  cid: 17,
  ownerId: 99,
  ownerName: 'Creator',
  publishedAt: 1750000000,
);

ReplyInfo _row(
  int id, {
  int parent = 0,
  int root = 0,
  List<ReplyInfo>? children,
}) => ReplyInfo(
  id: Int64(id),
  oid: Int64(81),
  mid: Int64(id + 10000),
  ctime: Int64(1750000100 + id),
  parent: Int64(parent),
  root: Int64(root),
  like: Int64(id),
  replies: children,
  trackInfo: 'never send',
  content: Content(message: 'row $id'),
);

Future<LuaService> _host(
  List<String> sources,
  Object? Function(Map<String, Object?> ctx) callback,
) async {
  final dir = await Directory.systemTemp.createTemp('lua-text-hook-');
  addTearDown(() => dir.delete(recursive: true));
  final host = LuaService.forTesting((source, hook, ctx) async {
    if (hook.isEmpty) {
      return {
        'api': 1,
        'id': 'text.fixture',
        'name': 'fixture',
        'hooks': ['content'],
        'contentSources': sources,
        'permissions': [
          'content.read',
          if (sources.contains('comments') || sources.contains('replies'))
            'comment.read',
          if (sources.contains('danmaku')) 'danmaku.read',
          if (sources.contains('subtitle')) 'subtitle.read',
        ],
      };
    }
    return callback(ctx);
  });
  addTearDown(host.dispose);
  await host.init(dir.path);
  await host.save('fixture');
  await host.setEnabled('text.fixture', true, approved: true);
  return host;
}

void main() {
  test(
    'comments retain pin, direct parent, creator and per-thread ranks',
    () async {
      final inputs = <Map<String, Object?>>[];
      final host = await _host(['comments', 'replies'], (ctx) {
        inputs.add(ctx);
        return [
          for (final item in ctx['items'] as List)
            {
              'keep': item['id'] != '12',
              'score': int.parse(item['id'] as String),
              'badge': 'tag',
            },
        ];
      });
      final main = MainListReply(
        upTop: _row(9),
        replies: [
          _row(
            1,
            children: [
              _row(10, parent: 1, root: 1),
              _row(11, parent: 10, root: 1),
              _row(12, parent: 1, root: 1),
              _row(13, parent: 1, root: 1),
            ],
          ),
          _row(2, children: [_row(20, parent: 2, root: 2)]),
        ],
      );
      await LuaCommentFilter(host).main(main, () => true, resource: _video);
      expect(inputs.map((ctx) => ctx['source']), ['comments', 'replies']);
      expect((inputs.first['items'] as List).first['isPinned'], true);
      expect(main.upTop.id.toInt(), 9);
      expect(main.replies.map((row) => row.id.toInt()), [2, 1]);
      expect(main.replies.first.replies.single.id.toInt(), 20);
      expect(main.replies.last.replies.map((row) => row.id.toInt()), [
        13,
        10,
        11,
      ]);
      expect(LuaContent.badge(main.replies.first, service: host), 'tag');
      final child = (inputs.last['items'] as List).singleWhere(
        (r) => r['id'] == '11',
      );
      expect(child['owner']['id'], '99');
      expect(child['author']['id'], '10011');
      expect(child['rootId'], '1');
      expect(child['parent']['id'], '10');
      expect(child['parent']['createdAt'], 1750000110);
      expect(child['resource']['publishedAt'], 1750000000);
      expect(child['resource']['id'], '81');
      expect(child['createdAt'], 1750000111);
      expect(child.toString(), isNot(contains('never send')));
    },
  );

  test(
    'dialogue keeps chronology and removed replies for tree placeholders',
    () async {
      final inputs = <Map<String, Object?>>[];
      final host = await _host(['replies'], (ctx) {
        inputs.add(ctx);
        return [false, true];
      });
      final rows = [_row(3, parent: 1), _row(4, parent: 3)];
      final removed = <Int64, ReplyInfo>{};
      final hidden = await LuaCommentFilter(host).replies(
        rows,
        () => true,
        resource: _video,
        root: _row(1),
        removed: removed,
        allowSort: false,
      );
      expect(hidden, isFalse);
      expect(inputs.single['canSort'], isFalse);
      expect(rows.single.id.toInt(), 4);
      expect(removed.keys.single.toInt(), 3);
    },
  );

  test(
    'same positions have distinct send times and no sender hash or commands',
    () async {
      final inputs = <Map<String, Object?>>[];
      final host = await _host(['danmaku'], (ctx) {
        inputs.add(ctx);
        return [true, false];
      });
      DanmakuElem dm(int time, {int mode = 1}) => DanmakuElem(
        content: 'body',
        mode: mode,
        progress: 4567,
        ctime: Int64(time),
        midHash: 'private',
        action: 'private',
        id: Int64(444),
      );
      final items = [dm(1750000300), dm(1750000500), dm(0, mode: 7)];
      final kept = await LuaMediaText(host)
          .filter(items, () => true, resource: _video);
      expect(kept, [items.first, items.last]);
      final rows = inputs.single['items'] as List;
      expect(inputs.single['canSort'], false);
      expect(inputs.single['canBadge'], false);
      expect(rows.map((row) => row['progressMs']), [4567, 4567]);
      expect(rows.map((row) => row['createdAt']), [1750000300, 1750000500]);
      expect(rows.first['owner']['id'], '99');
      expect(rows.first['cid'], '17');
      expect(rows.toString(), isNot(contains('private')));
    },
  );

  test('invalid later batch preserves the original segment', () async {
    var calls = 0;
    final host = await _host(['danmaku'], (ctx) {
      if (++calls == 2) return ['invalid'];
      return List.filled((ctx['items'] as List).length, false);
    });
    final items = List.generate(
      97,
      (i) => DanmakuElem(content: 'row $i', mode: 1),
    );
    final kept = await LuaMediaText(host)
        .filter(items, () => true, resource: _video);
    expect(calls, 2);
    expect(kept, same(items));
  });

  test(
    'subtitle content removes cues without altering language or timings',
    () async {
      final callbacks = <Map<String, Object?>>[];
      final host = await _host(['subtitle'], (ctx) {
        callbacks.add(ctx);
        return [false, true];
      });
      final cues = [
        const SmartSkipCue(startMs: 10, endMs: 60, text: 'a'),
        const SmartSkipCue(startMs: 90, endMs: 112, text: 'b'),
      ];
      final kept = await LuaMediaText(host).transform(
        cues,
        () => true,
        resource: _video,
        language: 'zh-Hans',
      );
      expect(kept.single, same(cues.last));
      final row = (callbacks.single['items'] as List).last;
      expect(row['language'], 'zh-Hans');
      expect(row['startMs'], 90);
      expect(row['endMs'], 112);
      expect(row['resourceType'], 'video');
    },
  );

  test('no stale creator metadata when intro or subject changes', () {
    final detail = VideoDetailData(
      aid: 81,
      bvid: 'BV81',
      owner: Owner(mid: 10),
    );
    final resource = LuaTextResource.video(
      aid: 82,
      bvid: 'BV82',
      cid: 90,
      detail: detail,
    );
    expect(resource.ownerId, isNull);
    final comment = LuaTextResource.reply(
      type: 17,
      oid: 81,
      upMid: 55,
      video: _video,
    );
    expect(comment.ownerId, 55);
    expect(comment.type, 'dynamic');
    expect(comment.bvid, isNull);
    expect(comment.publishedAt, isNull);
  });
}
