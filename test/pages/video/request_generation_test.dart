import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/video/base_quality.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/models/play_status.dart';
import 'package:ex_piliplus/plugin/pl_player/utils/playback_session.dart';
import 'package:ex_piliplus/plugin/pl_player/models/data_source.dart';
import 'package:ex_piliplus/models/common/video/video_type.dart';
import 'package:ex_piliplus/models_new/video/video_play_info/subtitle.dart';
import 'package:ex_piliplus/pages/video/controller.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account_manager/account_mgr.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _VideoController extends VideoDetailController {
  final appliedUrls = <String?>[];

  @override
  bool get isUgc => false;

  @override
  Future<void>? initPlayerIfNeeded(
    bool autoFullScreenFlag, {
    bool Function()? isCurrent,
  }) async {
    if (isCurrent?.call() ?? true) appliedUrls.add(videoUrl);
  }
}

class _MetadataPlayer implements PlPlayerController {
  final sources = <({DataSource source, Duration? seekTo})>[];
  (String, int)? _currentSource;
  final autoplay = <bool>[];
  @override
  bool get processing => false;
  @override
  PlayerStatus playerStatus = .playing;
  @override
  int positionInMilliseconds = 0;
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
  bool matchesPlaybackSource(String bvid, int cid) =>
      _currentSource == (bvid, cid);
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #setDataSource) {
      final isCurrent =
          invocation.namedArguments[#isCurrent] as bool Function()?;
      if (isCurrent != null && !isCurrent()) return Future<void>.value();
      autoplay.add(invocation.namedArguments[#autoplay] as bool);
      sources.add((
        source: invocation.positionalArguments.single as DataSource,
        seekTo: invocation.namedArguments[#seekTo] as Duration?,
      ));
      _currentSource = (
        invocation.namedArguments[#bvid] as String,
        invocation.namedArguments[#cid] as int,
      );
      (invocation.namedArguments[#onInit] as VoidCallback?)?.call();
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
  final heatmapRequests = <RequestOptions>[];
  final responseStatuses = <String, int>{};
  late Completer<void> heatmapRequested;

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
          if (options.uri.host == 'bvc.bilivideo.com') {
            heatmapRequests.add(options);
            heatmapRequested.complete();
          }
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
          final status = responseStatuses[key] ?? 200;
          if (status >= 400) {
            handler.reject(
              DioException.badResponse(
                statusCode: status,
                requestOptions: options,
                response: Response(
                  data: data,
                  statusCode: status,
                  requestOptions: options,
                ),
              ),
            );
            return;
          }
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
    heatmapRequests.clear();
    responseStatuses.clear();
    heatmapRequested = Completer<void>();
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

  for (final type in [VideoType.ugc, VideoType.pgc]) {
    test(
      'refresh $type preserves the latest pause and position, coalescing requests',
      () async {
        await GStorage.setting.put(SettingBoxKey.autoPlayEnable, true);
        final response = videoResponse(1);
        if (type == .pgc) response['data'] = {'video_info': response['data']};
        responses['1'] = Completer()..complete(response);
        final controller = _ReloadController()
          ..isVertical = false.obs
          ..args = {'progress': 15000}
          ..bvid = 'BV1'
          ..aid = 1
          ..cid = 1.obs
          ..vttSubtitlesIndex.value = 0
          ..videoType = type
          ..isFileSource = false;
        await controller.queryVideoUrl(fromReset: true);
        final player = controller._testPlayer;
        responses['1'] = Completer();
        final pending = controller.refreshPlayback();
        await controller.refreshPlayback();
        player
          ..playerStatus = .paused
          ..positionInMilliseconds = 37123;
        responses['1']!.complete(response);
        await pending;
        expect(player.sources.last.seekTo, const Duration(milliseconds: 37123));
        expect(player.autoplay.last, isFalse);
        player
          ..playerStatus = .playing
          ..positionInMilliseconds = 0;
        await controller.refreshPlayback();
        expect(player.sources.last.seekTo, Duration.zero);
        expect(player.autoplay.last, isTrue);
        expect(requestedPaths, [type.api, type.api, type.api]);
      },
    );
  }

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

  test(
    'two routes cannot apply the older response to the newer player',
    () async {
      final owner = PlaybackOwnership();
      final first = createController();
      final second = createController()..cid.value = 2;
      responses['1'] = Completer();
      responses['2'] = Completer();
      owner.activate(first.playbackSession);
      final a = first.queryVideoUrl();
      await Future<void>.delayed(Duration.zero);
      owner.activate(second.playbackSession);
      final b = second.queryVideoUrl();
      responses['2']!.complete(videoResponse(2));
      await b;
      responses['1']!.complete(videoResponse(1));
      await a;
      expect(first.appliedUrls, isEmpty);
      expect(first.videoUrl, isNull);
      expect(second.appliedUrls, ['https://example.com/2.mp4']);
      owner.activate(first.playbackSession);
      expect(first.resumePendingRequest(), isTrue);
      await first.queryVideoUrl();
      expect(first.appliedUrls, ['https://example.com/1.mp4']);
      expect(first.resumePendingRequest(), isFalse);
    },
  );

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

  Map<String, dynamic> heatmapResponse() => {
    'modules': [
      {'load_mode': 'other', 'params': <String, dynamic>{}},
      {
        'load_mode': 'pbp',
        'params': {
          'data': {
            'step_sec': 1,
            'events': {
              'default': [0, 10.5, 13],
            },
          },
        },
      },
    ],
  };

  Future<_MetadataController> initializeHeatmap() async {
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
      ..isFileSource = false
      ..vttSubtitlesIndex.value = 0;
    await controller.queryVideoUrl();
    controller._testPlayer.showChart = true;
    // The URL request and heatmap have the same CID. Replace its response only
    // after URL selection, then exercise the production initialization callback.
    responses['1'] = Completer();
    await controller.playerInit();
    await heatmapRequested.future.timeout(const Duration(seconds: 5));
    return controller;
  }

  test('heatmap uses the loader request and extracts its PBP module', () async {
    final controller = await initializeHeatmap();
    expect(heatmapRequests.single.queryParameters, {
      'aid': 1,
      'bvid': 'BV1',
      'cid': 1,
      'r': 'loader',
    });
    responses['1']!.complete(heatmapResponse());
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(controller.dmTrend.value, isA<Success<List<double>>>());
    expect(controller.dmTrend.value?.dataOrNull, [0.0, 10.5, 13.0]);
    expect(controller._testPlayer.sources, hasLength(1));
  });

  for (final response in [
    <String, dynamic>{},
    {'modules': <dynamic>[]},
    {
      'modules': [
        {'load_mode': 'pbp', 'params': null},
      ],
    },
    {
      'modules': [
        {
          'load_mode': 'pbp',
          'params': {
            'data': {
              'step_sec': 1,
              'events': {
                'default': ['invalid'],
              },
            },
          },
        },
      ],
    },
    {
      'modules': [
        {
          'load_mode': 'pbp',
          'params': {
            'data': {
              'step_sec': 0,
              'events': {
                'default': [1],
              },
            },
          },
        },
      ],
    },
  ]) {
    test(
      'unavailable heatmap data preserves initialized playback: $response',
      () async {
        final controller = await initializeHeatmap();
        responses['1']!.complete(response);
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(controller.dmTrend.value, const Error(null));
        expect(controller._testPlayer.sources, hasLength(1));
      },
    );
  }

  test('old episode heatmap response is ignored after reset', () async {
    final controller = await initializeHeatmap();
    controller.onReset();
    responses['1']!.complete(heatmapResponse());
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(controller.dmTrend.value, isNull);
  });

  test('failed heatmap request preserves initialized playback', () async {
    final controller = await initializeHeatmap();
    responseStatuses['1'] = 404;
    responses['1']!.complete({'message': 'Not found'});
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(controller.dmTrend.value, const Error(null));
    expect(controller._testPlayer.sources, hasLength(1));
  });

  testWidgets('only the optional PBP endpoint suppresses its error toast', (
    tester,
  ) async {
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: FlutterSmartDialog.init(),
        home: const Scaffold(),
      ),
    );
    await tester.pumpAndSettle();

    DioException requestError(String path) {
      final options = RequestOptions(path: path);
      return DioException.badResponse(
        statusCode: 404,
        requestOptions: options,
        response: Response(requestOptions: options, statusCode: 404),
      );
    }

    AccountManager.toast(
      requestError('https://bvc.bilivideo.com/pbp/data?aid=1&cid=1&r=loader'),
    );
    await tester.pump();
    expect(find.textContaining('Server error'), findsNothing);

    const otherUrl = 'https://api.bilibili.com/x/web-interface/view';
    AccountManager.toast(requestError(otherUrl));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining(otherUrl), findsOneWidget);
    final dismiss = SmartDialog.dismiss(status: SmartStatus.allToast);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await dismiss;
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
