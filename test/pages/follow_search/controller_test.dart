import 'dart:async';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/pages/follow_search/controller.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _MemoryBox implements Box<dynamic> {
  final Map<dynamic, dynamic> entries = {};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      entries.containsKey(key) ? entries[key] : defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async {
    entries[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PendingSearch {
  _PendingSearch(this.options, this.handler);

  final RequestOptions options;
  final RequestInterceptorHandler handler;

  String get keyword => options.queryParameters['name'] as String;
  int get page => options.queryParameters['pn'] as int;

  void respond(Map<String, dynamic> data) {
    handler.resolve(Response(requestOptions: options, data: data));
  }

  void succeed([int? mid]) => respond({
    'code': 0,
    'data': {
      'list': [
        if (mid != null) {'mid': mid, 'uname': 'UP $mid'},
      ],
    },
  });

  void fail() => respond({'code': -1, 'message': 'search failed'});

  void malformed() => respond({
    'code': 0,
    'data': {'list': 42},
  });
}

void main() {
  final cache = _MemoryBox();
  late FollowSearchController controller;
  late StreamController<_PendingSearch> pending;
  late StreamIterator<_PendingSearch> requests;
  late List<_PendingSearch> sent;
  var closed = false;

  Future<_PendingSearch> nextRequest() async {
    expect(await requests.moveNext(), isTrue);
    return requests.current;
  }

  List<int> resultMids() =>
      controller.loadingState.value.data!.map((item) => item.mid).toList();

  void closeController() {
    if (closed) return;
    controller.onClose();
    closed = true;
  }

  setUpAll(() async {
    GStorage.setting = _MemoryBox();
    GStorage.localCache = cache;
    await GStorage.setting.put(SettingBoxKey.retryCount, 0);
    Request();
    Request.dio.interceptors.clear();
  });

  setUp(() async {
    await cache.put(
      LocalCacheKey.timeStamp,
      DateTime.now().millisecondsSinceEpoch,
    );
    await cache.put(LocalCacheKey.mixinKey, 'test-wbi-key');
    closed = false;
    controller = FollowSearchController(1001);
    pending = StreamController<_PendingSearch>();
    requests = StreamIterator(pending.stream);
    sent = [];
    Request.dio.interceptors
      ..clear()
      ..add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, Api.followSearch);
            expect(options.queryParameters['vmid'], 1001);
            final request = _PendingSearch(options, handler);
            sent.add(request);
            pending.add(request);
          },
        ),
      );
  });

  tearDown(() async {
    closeController();
    await requests.cancel();
    await pending.close();
  });

  test(
    'a new submitted search starts immediately and keeps its results',
    () async {
      controller.editController.text = 'A';
      final firstLoad = controller.onRefresh();
      final first = await nextRequest();
      controller.editController.text = 'B';
      final secondLoad = controller.onRefresh();
      final second = await nextRequest();

      expect([first.keyword, second.keyword], ['A', 'B']);
      expect([first.page, second.page], [1, 1]);
      second.succeed(2002);
      await secondLoad;
      first.succeed(1001);
      await firstLoad;

      expect(controller.editController.text, 'B');
      expect(resultMids(), [2002]);
      expect(controller.page, 2);
      expect(controller.isLoading, isFalse);
    },
  );

  for (final malformed in [false, true]) {
    test(
      'obsolete ${malformed ? 'exception' : 'error'} leaves the latest request loading',
      () async {
        controller.editController.text = 'A';
        final firstLoad = controller.onRefresh();
        final first = await nextRequest();
        controller.editController.text = 'B';
        final secondLoad = controller.onRefresh();
        final second = await nextRequest();

        if (malformed) {
          first.malformed();
        } else {
          first.fail();
        }
        await firstLoad;
        expect(controller.loadingState.value, isA<Loading>());
        expect(controller.isLoading, isTrue);
        expect(controller.page, 1);

        second.succeed(2002);
        await secondLoad;
        expect(resultMids(), [2002]);
        expect(controller.isLoading, isFalse);
      },
    );
  }

  test(
    'pagination retains the submitted keyword and stops at an empty page',
    () async {
      controller.editController.text = 'A';
      final firstLoad = controller.onRefresh();
      (await nextRequest()).succeed(1001);
      await firstLoad;

      controller.editController.text = 'unsubmitted B';
      final nextLoad = controller.onLoadMore();
      final next = await nextRequest();
      await controller.onLoadMore();
      expect(sent.length, 2);
      expect(next.keyword, 'A');
      expect(next.page, 2);
      next.succeed(1002);
      await nextLoad;
      expect(resultMids(), [1001, 1002]);

      final emptyLoad = controller.onLoadMore();
      final empty = await nextRequest();
      expect(empty.keyword, 'A');
      expect(empty.page, 3);
      empty.succeed();
      await emptyLoad;
      expect(controller.isEnd, isTrue);
      await controller.onLoadMore();
      expect(sent.length, 3);
      expect(resultMids(), [1001, 1002]);
    },
  );

  test('an old pagination response cannot append to a new search', () async {
    controller.editController.text = 'A';
    final firstLoad = controller.onRefresh();
    (await nextRequest()).succeed(1001);
    await firstLoad;
    final pageLoad = controller.onLoadMore();
    final oldPage = await nextRequest();

    controller.editController.text = 'B';
    final newLoad = controller.onRefresh();
    final newSearch = await nextRequest();
    newSearch.succeed(2002);
    await newLoad;
    oldPage.succeed(1002);
    await pageLoad;

    expect(resultMids(), [2002]);
    expect(controller.page, 2);
    expect(controller.isEnd, isFalse);
  });

  test(
    'clearing and submitting whitespace invalidate pending results',
    () async {
      controller.editController.text = 'A';
      final load = controller.onRefresh();
      final request = await nextRequest();
      controller.onClear();
      expect(controller.editController.text, isEmpty);
      request.succeed(1001);
      await load;
      expect(controller.loadingState.value, isA<Loading>());
      expect(controller.page, 1);
      expect(controller.isLoading, isFalse);

      controller.editController.text = '   ';
      await controller.onRefresh();
      await controller.onLoadMore();
      expect(sent.length, 1);
      expect(controller.loadingState.value, isA<Loading>());
    },
  );

  for (final malformed in [false, true]) {
    test(
      'a current ${malformed ? 'exception' : 'error'} releases loading and can retry',
      () async {
        controller.editController.text = 'A';
        final load = controller.onRefresh();
        final request = await nextRequest();
        if (malformed) {
          request.malformed();
        } else {
          request.fail();
        }
        await load;
        expect(controller.loadingState.value, isA<Error>());
        expect(controller.isLoading, isFalse);
        expect(controller.page, 1);

        final retryLoad = controller.onReload();
        final retry = await nextRequest();
        expect(retry.keyword, 'A');
        expect(retry.page, 1);
        retry.succeed(1001);
        await retryLoad;
        expect(resultMids(), [1001]);
      },
    );
  }

  test(
    'a failed next page preserves results and retries the same page',
    () async {
      controller.editController.text = 'A';
      final load = controller.onRefresh();
      (await nextRequest()).succeed(1001);
      await load;

      final failedLoad = controller.onLoadMore();
      (await nextRequest()).fail();
      await failedLoad;
      expect(resultMids(), [1001]);
      expect(controller.page, 2);
      expect(controller.isLoading, isFalse);

      final retryLoad = controller.onLoadMore();
      final retry = await nextRequest();
      expect(retry.page, 2);
      retry.succeed(1002);
      await retryLoad;
      expect(resultMids(), [1001, 1002]);
    },
  );

  test(
    'closing the page ignores pending responses and further requests',
    () async {
      controller.editController.text = 'A';
      final load = controller.onRefresh();
      final request = await nextRequest();
      final state = controller.loadingState.value;
      closeController();
      request.succeed(1001);
      await load;
      await controller.onRefresh();
      await controller.onLoadMore();

      expect(controller.loadingState.value, same(state));
      expect(controller.page, 1);
      expect(controller.isLoading, isFalse);
      expect(sent.length, 1);
    },
  );
}
