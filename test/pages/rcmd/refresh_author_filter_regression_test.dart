import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/models/common/rcmd_source.dart';
import 'package:ex_piliplus/pages/rcmd/controller.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/global_data.dart';
import 'package:ex_piliplus/utils/recommend_filter.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final requests = <RequestOptions>[];
  var responseNumber = 0;

  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
    await GStorage.localCache.putAll({
      LocalCacheKey.timeStamp: DateTime.now().millisecondsSinceEpoch,
      LocalCacheKey.mixinKey: 'a' * 32,
    });
    Request();
    Request.dio.interceptors.clear();
    Request.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          if (options.path == '/x/frontend/finger/spi') {
            handler.resolve(
              Response(
                requestOptions: options,
                data: {
                  'code': 0,
                  'data': {'b_3': 'test-device', 'b_4': 'test-device'},
                },
              ),
            );
            return;
          }
          if (options.path != Api.recommendListWeb &&
              options.path != Api.recommendListApp) {
            handler.reject(DioException(requestOptions: options));
            return;
          }
          responseNumber++;
          final items = [
            for (final mid in [12345678901, 12345])
              {
                'id': responseNumber * 100 + (mid == 12345 ? 2 : 1),
                'param': '${responseNumber * 100 + (mid == 12345 ? 2 : 1)}',
                'bvid': 'BV$mid',
                'cid': mid,
                'goto': 'av',
                'card_goto': 'av',
                'can_play': 1,
                'title': 'Refresh $responseNumber video $mid',
                'duration': 60,
                'owner': {'mid': mid, 'name': 'blocked-author $mid'},
                'args': {'up_id': mid, 'up_name': 'blocked-author $mid'},
                'player_args': {
                  'aid': responseNumber * 100 + (mid == 12345 ? 2 : 1),
                  'cid': mid,
                  'duration': 60,
                },
                'stat': {'view': 10000, 'like': 1000},
                'cover_left_text_1': '10000',
                'cover_left_text_2': '100',
              },
          ];
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'code': 0,
                'data': {'item': items, 'items': items},
              },
            ),
          );
        },
      ),
    );
    Accounts.main;
    await Future<void>.delayed(Duration.zero);
    RecommendFilter.minDurationForRcmd = 0;
    RecommendFilter.minPlayForRcmd = 0;
    RecommendFilter.minLikeRatioForRecommend = 0;
    RecommendFilter.enableFilter = false;
    GlobalData().blackMids.clear();
  });

  setUp(() {
    requests.clear();
    responseNumber = 0;
  });

  tearDown(() {
    ReplyGrpc.replyUsernameFilterList = '';
    ReplyGrpc.replyUidLengthLimit = 0;
  });

  tearDownAll(Hive.close);

  for (final filters in [
    (name: 'off', username: '', uidLimit: 0),
    (name: 'UID only', username: '', uidLimit: 8),
    (name: 'nickname only', username: 'blocked-author', uidLimit: 0),
    (name: 'UID and nickname', username: 'blocked-author', uidLimit: 8),
  ]) {
    for (final source in RcmdSource.values) {
      test(
        '$source video refresh publishes new cards without comment requests with ${filters.name}',
        () async {
          await GStorage.setting.put(
            SettingBoxKey.replyUsernameFilterList,
            filters.username,
          );
          await GStorage.setting.put(
            SettingBoxKey.replyUidLengthLimit,
            filters.uidLimit,
          );
          ReplyGrpc.replyUsernameFilterList = filters.username;
          ReplyGrpc.replyUidLengthLimit = filters.uidLimit;
          final controller =
              RcmdController(
                  useDesktopFeed: false,
                  source: source,
                  minUpFollowerCount: 0,
                  lookupFollowers: (mids, {timeout}) => throw StateError(
                    'Disabled follower filtering requested statistics.',
                  ),
                )
                ..page = 0
                ..enableSaveLastData = false
                ..savedRcmdTip = false;
          addTearDown(controller.onClose);

          await controller.queryData();
          expect(
            controller.loadingState.value.dataOrNull?.map((video) => video.aid),
            [101, 102],
          );
          await controller.onRefresh();

          expect(controller.isLoading, isFalse);
          expect(controller.followerFilterPaused, isFalse);
          expect(controller.page, 1);
          expect(
            controller.loadingState.value.dataOrNull?.map((video) => video.aid),
            [201, 202],
          );
          expect(
            controller.loadingState.value.dataOrNull?.map(
              (video) => video.owner.mid,
            ),
            [12345678901, 12345],
          );
          expect(requests.map((request) => request.path), [
            source == RcmdSource.app
                ? Api.recommendListApp
                : Api.recommendListWeb,
            source == RcmdSource.app
                ? Api.recommendListApp
                : Api.recommendListWeb,
          ]);
          expect(
            requests.map(
              (request) =>
                  request.queryParameters[source == RcmdSource.app
                      ? 'idx'
                      : 'fresh_idx'],
            ),
            [0, 0],
          );
        },
      );
    }
  }
}
