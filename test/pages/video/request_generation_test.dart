import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/models/common/video/base_quality.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/models/data_source.dart';
import 'package:ex_piliplus/models/common/video/video_type.dart';
import 'package:ex_piliplus/models_new/video/video_play_info/subtitle.dart';
import 'package:ex_piliplus/pages/video/controller.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

class _VideoController extends VideoDetailController {
  final appliedUrls = <String?>[];

  @override
  bool get isUgc => false;

  @override
  Future<void>? initPlayerIfNeeded(bool autoFullScreenFlag) async {
    appliedUrls.add(videoUrl);
  }
}

class _MetadataPlayer implements PlPlayerController {
  final sources = <({DataSource source, Duration? seekTo})>[];
  @override
  final brightness = (-1.0).obs;
  @override
  int? cacheVideoQa = VideoQuality.high1080.code;
  @override
  bool get enableSponsorBlock => false;
  @override
  bool get enableAudioNormalization => false;
  @override
  bool get tryLook => false;
  @override
  bool get enableBlock => false;
  @override
  bool get enablePgcSkip => false;
  bool showChart = false;
  @override
  bool get showDmChart => showChart;
  @override
  bool get showViewPoints => true;
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #setDataSource) {
      sources.add((
        source: invocation.positionalArguments.single as DataSource,
        seekTo: invocation.namedArguments[#seekTo] as Duration?,
      ));
      return Future<void>.value();
    }
    return null;
  }
}

class _MetadataController extends _VideoController {
  final _testPlayer = _MetadataPlayer();
  @override
  PlPlayerController get plPlayerController => _testPlayer;
}

class _ReloadController extends VideoDetailController {
  final _testPlayer = _MetadataPlayer();

  @override
  PlPlayerController get plPlayerController => _testPlayer;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final responses = <String, Completer<Map<String, dynamic>>>{};
  final requestedPaths = <String>[];

  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
    await GStorage.localCache.putAll({
      LocalCacheKey.timeStamp: DateTime.now().millisecondsSinceEpoch,
      LocalCacheKey.mixinKey: 'a' * 32,
    });
    Request();
    Request.dio.interceptors.clear();
    Request.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          requestedPaths.add(options.path);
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
          final key = options.path == Api.playInfo
              ? 'play-info'
              : options.queryParameters['cid']?.toString() ?? options.path;
          final response = responses[key];
          if (response == null) {
            handler.reject(DioException(requestOptions: options));
            return;
          }
          final data = await response.future;
          handler.resolve(Response(data: data, requestOptions: options));
        },
      ),
    );
    Accounts.main;
    await Future<void>.delayed(Duration.zero);
  });

  tearDownAll(Hive.close);

  setUp(() {
    responses.clear();
    requestedPaths.clear();
    ReplyGrpc.replyUsernameFilterList = '';
    ReplyGrpc.replyUidLengthLimit = 0;
  });

  tearDown(() {
    ReplyGrpc.replyUsernameFilterList = '';
    ReplyGrpc.replyUidLengthLimit = 0;
  });

  _VideoController createController() => _VideoController()
    ..args = {}
    ..bvid = 'BV1'
    ..aid = 1
    ..cid = 1.obs
    ..videoType = VideoType.ugc
    ..isFileSource = false;

  Map<String, dynamic> videoResponse(int cid) => {
    'code': 0,
    'data': {
      'quality': 80,
      'durl': [
        {'url': 'https://example.com/$cid.mp4', 'length': 1000},
      ],
    },
  };

  for (final filters in [
    (name: 'off', username: '', uidLimit: 0),
    (name: 'UID only', username: '', uidLimit: 8),
    (name: 'nickname only', username: 'bili|blocked-author', uidLimit: 0),
    (name: 'UID and nickname', username: 'bili|blocked-author', uidLimit: 8),
  ]) {
    for (final position in [
      const Duration(seconds: 2),
      const Duration(seconds: 36),
    ]) {
      test(
        'video reload preserves $position without comment requests with ${filters.name}',
        () async {
          await GStorage.setting.put(SettingBoxKey.autoPlayEnable, true);
          await GStorage.setting.put(SettingBoxKey.subtitlePreferenceV2, 0);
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
          responses['1'] = Completer()..complete(videoResponse(1));
          final controller = _ReloadController()
            ..isVertical = false.obs
            ..args = {'progress': 15000}
            ..bvid = 'BV1'
            ..aid = 1
            ..cid = 1.obs
            // Keep the already-loaded metadata state of an active player.
            ..vttSubtitlesIndex.value = 0
            ..videoType = VideoType.ugc
            ..isFileSource = false
            ..playedTime = position;

          await controller.queryVideoUrl(fromReset: true);
          await Future<void>.delayed(Duration.zero);

          expect(controller.isQuerying, isFalse);
          expect(controller._testPlayer.sources, hasLength(1));
          final applied = controller._testPlayer.sources.single;
          expect(applied.source, isA<NetworkSource>());
          expect(applied.source.videoSource, 'https://example.com/1.mp4');
          expect(applied.seekTo, position);
          expect(controller.args['progress'], 15000);
          expect(requestedPaths, [Api.ugcUrl]);
        },
      );
    }
  }

  test('new episode request supersedes pending old playback URL', () async {
    responses['1'] = Completer();
    responses['2'] = Completer();
    final controller = createController();
    final first = controller.queryVideoUrl();
    await Future<void>.delayed(Duration.zero);
    controller
      ..onReset()
      ..cid.value = 2;
    final second = controller.queryVideoUrl();
    await Future<void>.delayed(Duration.zero);
    responses['2']!.complete(videoResponse(2));
    await second;
    expect(controller.isQuerying, isFalse);
    responses['1']!.complete(videoResponse(1));
    await first;
    expect(controller.appliedUrls, ['https://example.com/2.mp4']);
    expect(controller.videoUrl, 'https://example.com/2.mp4');
  });

  test('same-episode URL refresh preserves pending play metadata', () async {
    responses['1'] = Completer()..complete(videoResponse(1));
    responses['play-info'] = Completer();
    final controller = _MetadataController()
      ..isVertical = false.obs
      ..args = {}
      ..bvid = 'BV1'
      ..aid = 1
      ..cid = 1.obs
      ..videoType = VideoType.ugc
      ..isFileSource = false;
    await GStorage.setting.put(SettingBoxKey.subtitlePreferenceV2, 0);
    await controller.queryVideoUrl();
    await controller.playerInit();
    expect(controller.vttSubtitlesIndex.value, 0);
    await controller.queryVideoUrl(fromReset: true);
    responses['play-info']!.complete({
      'code': 0,
      'data': {
        'subtitle': {
          'subtitles': [
            {
              'id': 7,
              'lan': 'zh',
              'lan_doc': 'Chinese',
              'subtitle_url': 'https://example.com/metadata-subtitle',
            },
          ],
        },
      },
    });
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(controller.subtitles.single.id, 7);
  });

  test('old episode heatmap response is ignored after reset', () async {
    responses['1'] = Completer()..complete(videoResponse(1));
    responses['play-info'] = Completer()
      ..complete({'code': 0, 'data': <String, dynamic>{}});
    final controller = _MetadataController()
      ..isVertical = false.obs
      ..args = {}
      ..bvid = 'BV1'
      ..aid = 1
      ..cid = 1.obs
      ..videoType = VideoType.ugc
      ..isFileSource = false;
    await controller.queryVideoUrl();
    controller._testPlayer.showChart = true;
    // The URL request and heatmap have the same CID. Replace its response only
    // after URL selection, then exercise the production initialization callback.
    responses['1'] = Completer();
    await controller.playerInit();
    await Future<void>.delayed(Duration.zero);
    controller.onReset();
    responses['1']!.complete({
      'step_sec': 5,
      'events': {
        'default': [0.1, 0.2],
      },
    });
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(controller.dmTrend.value, isNull);
  });

  test(
    'subtitle arriving after reset is ignored without touching cache',
    () async {
      const url = 'https://example.com/subtitle';
      responses[url] = Completer();
      final controller = createController();
      controller.subtitles.add(
        Subtitle(id: 1, lan: 'zh', subtitleUrl: url),
      );
      final pending = controller.setSubtitle(1);
      await Future<void>.delayed(Duration.zero);
      controller.onReset();
      responses[url]!.complete({'body': <dynamic>[]});
      await pending;
      expect(controller.vttSubtitles, isEmpty);
      expect(controller.vttSubtitlesIndex.value, -1);
    },
  );
}
