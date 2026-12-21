import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/models/common/video/base_quality.dart';
import 'package:ex_piliplus/pages/live_room/controller.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

class _LiveController extends LiveRoomController {
  _LiveController() : super('live-request-test');

  bool closed = false;
  @override
  bool get isClosed => closed;
  @override
  bool get isMainLogin => false;

  final applied = <int?>[];
  Completer<void>? initialization;

  @override
  Future<void>? initLiveUrl({
    int streamIndex = 0,
    int formatIndex = 0,
    int codecIndex = 0,
    int liveUrlIndex = 0,
  }) {
    applied.add(ruid);
    return initialization?.future ?? Future<void>.value();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final requests = <String, List<Completer<Map<String, dynamic>>>>{};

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
          final response = Completer<Map<String, dynamic>>();
          requests.putIfAbsent(options.path, () => []).add(response);
          handler.resolve(
            Response(data: await response.future, requestOptions: options),
          );
        },
      ),
    );
    Get.routing.args = 1;
  });

  setUp(requests.clear);
  tearDownAll(Hive.close);

  Future<void> waitFor(String path, int count) async {
    for (var i = 0; i < 100 && (requests[path]?.length ?? 0) < count; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(requests[path]?.length, count);
  }

  Map<String, dynamic> playback(int uid) => {
    'code': 0,
    'data': {
      'live_status': 1,
      'uid': uid,
      'room_id': 1,
      'playurl_info': {
        'playurl': {
          'stream': [
            {
              'format': [
                {
                  'codec': [
                    {
                      'current_qn': 80,
                      'accept_qn': [80],
                      'base_url': '/stream',
                      'url_info': [
                        {'host': 'https://cdn.example', 'extra': ''},
                      ],
                    },
                  ],
                },
              ],
            },
          ],
        },
      },
    },
  };
  Map<String, dynamic> metadata(String title) => {
    'code': 0,
    'data': {
      'room_info': {'title': title},
    },
  };

  test('latest live URL request wins over a late earlier response', () async {
    final controller = _LiveController()
      ..currentQn.value = LiveQuality.fromCode(80);
    final first = controller.queryLiveUrl();
    await waitFor(Api.liveRoomInfo, 1);
    final second = controller.queryLiveUrl();
    await waitFor(Api.liveRoomInfo, 2);
    requests[Api.liveRoomInfo]![1].complete(playback(2));
    await second;
    requests[Api.liveRoomInfo]![0].complete(playback(1));
    await first;
    expect(controller.applied, [2]);
    expect(controller.ruid, 2);
    expect(controller.isLoaded.value, isTrue);
  });

  test('URL success and error after closing have no effect', () async {
    for (final result in [
      playback(3),
      {'code': -400, 'message': 'old error'},
    ]) {
      final controller = _LiveController()
        ..currentQn.value = LiveQuality.fromCode(80);
      final count = (requests[Api.liveRoomInfo]?.length ?? 0) + 1;
      final pending = controller.queryLiveUrl();
      await waitFor(Api.liveRoomInfo, count);
      controller.closed = true;
      requests[Api.liveRoomInfo]!.last.complete(result);
      await pending;
      expect(controller.applied, isEmpty);
      expect(controller.isLoaded.value, isFalse);
    }
  });

  test(
    'closing during initialization does not mark live playback loaded',
    () async {
      final controller = _LiveController()
        ..currentQn.value = LiveQuality.fromCode(80)
        ..initialization = Completer<void>();
      final pending = controller.queryLiveUrl();
      await waitFor(Api.liveRoomInfo, 1);
      requests[Api.liveRoomInfo]!.single.complete(playback(4));
      while (controller.applied.isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      controller.closed = true;
      controller.initialization!.complete();
      await pending;
      expect(controller.isLoaded.value, isFalse);
    },
  );

  test(
    'room metadata ignores stale responses and closed controllers',
    () async {
      final controller = _LiveController();
      final first = controller.queryLiveInfoH5();
      await waitFor(Api.liveRoomInfoH5, 1);
      final second = controller.queryLiveInfoH5();
      await waitFor(Api.liveRoomInfoH5, 2);
      requests[Api.liveRoomInfoH5]![1].complete(metadata('latest'));
      await second;
      requests[Api.liveRoomInfoH5]![0].complete(metadata('old'));
      await first;
      expect(controller.title.value, 'latest');

      final closedRequest = controller.queryLiveInfoH5();
      await waitFor(Api.liveRoomInfoH5, 3);
      controller.closed = true;
      requests[Api.liveRoomInfoH5]![2].complete(metadata('closed'));
      await closedRequest;
      expect(controller.title.value, 'latest');
    },
  );
}
