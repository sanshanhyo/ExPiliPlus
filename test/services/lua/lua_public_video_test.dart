import 'dart:io';

import 'package:yuri/pages/common/common_list_controller.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/lua/lua_content.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/model_hot_video_item.dart';
import 'package:yuri/models/model_rec_video_item.dart';
import 'package:yuri/models/search/result.dart';
import 'package:yuri/models_new/space/space_archive/data.dart';
import 'package:yuri/models_new/space/space_archive/item.dart';
import 'package:yuri/services/lua/lua_public_video.dart';
import 'package:yuri/services/lua/lua_video_hooks.dart';

class _Fixture extends CommonListController<List<int>, int> {
  final requests = <int>[];
  @override
  Future<LoadingState<List<int>>> customGetData() =>
      LuaPublicVideo.page<List<int>, int>(
        source: 'popular',
        first: page,
        fetch: (n) async {
          requests.add(n);
          return Success([n]);
        },
        rows: (data) => data,
        replace: (_, items) => items,
        current: () => true,
        consumed: consumeFilteredPage,
        transform: (items) async => items.first < 4 ? [] : items,
      );
}

void main() {
  test(
    'a capped empty page can be resumed explicitly without automatic loops',
    () async {
      final feed = _Fixture();
      addTearDown(feed.onClose);
      await feed.queryData();
      expect(feed.requests, [1, 2, 3]);
      expect(feed.isEnd, isFalse);
      expect(feed.filteredPagePending, isTrue);
      await feed.onLoadMore();
      expect(feed.requests, [1, 2, 3]);
      await feed.resumeFilteredPage();
      expect(feed.requests, [1, 2, 3, 4]);
      expect(feed.loadingState.value.data, [4]);
      expect(feed.filteredPagePending, isFalse);
      expect(feed.page, 5);
    },
  );
  test('space rows carry owner and raw cursor across host filtering, scoring and badges', () async {
    final temp = await Directory.systemTemp.createTemp('yuri-public-');
    final calls = <Map<String, Object?>>[];
    final service = LuaService.forTesting((id, hook, input) async {
      if (hook.isEmpty) {
        return {
          'id': 'test.archive',
          'name': 'Test',
          'api': 1,
          'hooks': ['content'],
          'contentSources': ['space'],
          'permissions': ['content.read', 'video.read'],
        };
      }
      calls.add(input);
      return [
        false,
        true,
        {'score': 4, 'badge': 'saved'},
        false,
      ];
    });
    addTearDown(() async {
      await service.flush();
      service.dispose();
      await temp.delete(recursive: true);
    });
    await service.init(temp.path);
    await service.save('fixture');
    await service.setEnabled('test.archive', true, approved: true);
    final rows = [
      for (int i = 0; i < 4; i++)
        SpaceArchiveItem.fromJson({
          'title': 'Upload',
          'param': '$i',
          'pubdate': 1600000000 + i,
          'uri': 'private',
        }),
    ];
    final page = SpaceArchiveData(item: rows);
    final shown = await LuaContent.process(
      rows,
      source: 'space',
      service: service,
      describe: (item) => LuaPublicVideo.describe(item, spaceId: 99),
    );
    page.replaceVisible(shown);
    expect(calls.single.toString(), isNot(contains('private')));
    final sent = (calls.single['items'] as List).first as Map;
    expect(sent['owner'], {'id': '99'});
    expect(sent['publishedAt'], 1600000000);
    expect(shown, [rows[2], rows[1]]);
    expect(page.firstCursor, '0');
    expect(page.lastCursor, '3');
    expect(LuaContent.badge(shown.first, service: service), 'saved');
    await service.setEnabled('test.archive', false);
    expect(LuaContent.badge(shown.first, service: service), isNull);
  });

  test('public category and counts do not include user or URL data', () {
    final video = HotVideoItemModel.fromJson({
      'title': 'Published',
      'bvid': 'BVexample',
      'cid': 871,
      'aid': 777,
      'duration': 204,
      'ctime': 1699999999,
      'pubdate': 1700000000,
      'owner': {'name': 'A', 'mid': 9876543210, 'face': 'secret'},
      'stat': {
        'view': 45,
        'like': 4,
        'coin': 3,
        'reply': 5,
        'favorite': 6,
        'share': 7,
        'danmaku': 8,
      },
      'tname': 'News',
      'progress': 120,
      'pic': 'secret',
      'redirect_url': 'secret',
    }, rankPosition: 40);
    final data = LuaPublicVideo.describe(video, parentBvid: 'BVparent')!;
    expect(data['owner'], {'name': 'A', 'id': '9876543210'});
    expect(data['author'], data['owner']);
    expect(data['publishedAt'], 1700000000);
    expect(data['createdAt'], 1699999999);
    expect(data['rank'], 40);
    expect(data['category'], 'News');
    expect(data['parent'], {'id': 'BVparent', 'type': 'video'});
    expect(data['stats'], {
      'views': 45,
      'likes': 4,
      'coins': 3,
      'replies': 5,
      'favorites': 6,
      'shares': 7,
      'danmaku': 8,
    });
    expect(data.containsKey('progress'), isFalse);
    expect(data.toString(), isNot(contains('secret')));
    expect(luaPublicVideo(video), (
      title: 'Published',
      duration: 204,
      views: 45,
      coins: 3,
    ));
  });

  test(
    'uploader IDs and exact times survive, relative strings are not guessed',
    () {
      final row = SpaceArchiveItem.fromJson({
        'title': 'A',
        'param': '22',
        'publish_time_text': 'Today',
        'author': 'owner',
      });
      final fields = LuaPublicVideo.describe(row, spaceId: 2468)!;
      expect(fields['owner'], {'name': 'owner', 'id': '2468'});
      expect(fields.containsKey('publishedAt'), isFalse);
      final user = SearchUserItemModel(
        mid: 17,
        uname: '<em>Ab</em>c',
        fans: 9,
        videos: 4,
        usign: 'private',
      );
      final uploader = LuaPublicVideo.describe(user)!;
      expect(uploader['title'], 'Abc');
      expect(uploader['type'], 'uploader');
      expect(uploader.toString(), isNot(contains('private')));
      final nonVideo = RcmdVideoItemModel.fromJson({
        'title': 'Not a video',
        'duration': 0,
        'goto': 'picture',
        'owner': <String, dynamic>{},
        'stat': <String, dynamic>{},
      });
      expect(LuaPublicVideo.describe(nonVideo), isNull);
    },
  );

  test('server cursors survive masking and sorting in both directions', () {
    final rows = [
      for (int i = 9; i > 0; i--)
        SpaceArchiveItem.fromJson({'title': 'Upload', 'param': '$i'}),
    ];
    final page = SpaceArchiveData(item: rows)
      ..replaceVisible(rows.sublist(1, 4).reversed.toList());
    expect(page.item!.first.param, '6');
    expect(page.firstCursor, '9');
    expect(page.lastCursor, '1');
    page.replaceVisible([]);
    expect(page.firstCursor, '9');
    expect(page.lastCursor, '1');
  });

  test('numbered refills are bounded and publish the raw page index', () async {
    final requested = <int>[];
    int? cursor;
    Future<LoadingState<List<int>>> load(bool allHidden) =>
        LuaPublicVideo.page<List<int>, int>(
          source: 'popular',
          first: 5,
          fetch: (n) async {
            requested.add(n);
            return Success([n]);
          },
          rows: (v) => v,
          replace: (_, v) => v,
          current: () => true,
          consumed: (n, _) => cursor = n,
          transform: (v) async => allHidden || v.first == 5 ? [] : v,
        );
    expect((await load(false)).data, [6]);
    expect(requested, [5, 6]);
    expect(cursor, 6);
    requested.clear();
    expect((await load(true)).data, isEmpty);
    expect(requested, [5, 6, 7]);
    expect(cursor, 7);
  });

  test('stale masks cannot advance a newer request', () async {
    int? cursor;
    bool valid = true;
    final result = await LuaPublicVideo.page<List<int>, int>(
      source: 'popular',
      first: 5,
      fetch: (n) async => Success([n]),
      rows: (v) => v,
      replace: (_, v) => v,
      current: () => valid,
      consumed: (n, _) => cursor = n,
      transform: (v) async {
        valid = false;
        return [];
      },
    );
    expect(cursor, isNull);
    expect(result.data, [5]);
  });

  test('with no active subscriber, use original list by identity', () async {
    final rows = [Object()];
    expect(await LuaPublicVideo.apply('space', rows), same(rows));
  });
}
