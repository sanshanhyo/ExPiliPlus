import 'dart:async';

import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/pages/common/common_data_controller.dart';
import 'package:ex_piliplus/pages/common/common_list_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class _ListController extends CommonListController<List<int>, int> {
  final requests = <Completer<LoadingState<List<int>>>>[];

  @override
  Future<LoadingState<List<int>>> customGetData() {
    final pending = Completer<LoadingState<List<int>>>();
    requests.add(pending);
    return pending.future;
  }
}

class _DataController extends CommonDataController<int, int> {
  final requests = <Completer<LoadingState<int>>>[];

  @override
  Future<LoadingState<int>> customGetData() {
    final pending = Completer<LoadingState<int>>();
    requests.add(pending);
    return pending.future;
  }
}

void main() {
  test(
    'reload replaces pending load-more and ignores its late response',
    () async {
      final controller = _ListController()
        ..loadingState.value = const Success([1, 2])
        ..page = 2;
      addTearDown(controller.onClose);
      final more = controller.onLoadMore();
      final reload = controller.onReload();
      expect(controller.requests, hasLength(2));
      controller.requests[1].complete(const Success([10]));
      await reload;
      controller.requests[0].complete(const Success([3, 4]));
      await more;
      expect(controller.loadingState.value.data, [10]);
      expect(controller.page, 2);
      expect(controller.isLoading, isFalse);
    },
  );

  test('obsolete failure cannot clear the current request lock', () async {
    final controller = _ListController();
    addTearDown(controller.onClose);
    final first = controller.onRefresh();
    final second = controller.onRefresh();
    controller.requests[0].completeError(StateError('old parse failure'));
    await first;
    expect(controller.isLoading, isTrue);
    controller.requests[1].complete(const Success([2]));
    await second;
    expect(controller.loadingState.value.data, [2]);
    expect(controller.isLoading, isFalse);
  });

  test('list parse exception becomes retryable error', () async {
    final controller = _ListController();
    addTearDown(controller.onClose);
    final first = controller.onRefresh();
    controller.requests[0].completeError(const FormatException('invalid data'));
    await first;
    expect(controller.loadingState.value, isA<Error>());
    expect(controller.isLoading, isFalse);
    final retry = controller.onRefresh();
    controller.requests[1].complete(const Success([5]));
    await retry;
    expect(controller.loadingState.value.data, [5]);
  });

  test(
    'load-more parse failure keeps existing list and allows retry',
    () async {
      final existingItems = <int>[1];
      final controller = _ListController()
        ..loadingState.value = Success(existingItems);
      addTearDown(controller.onClose);
      final more = controller.onLoadMore();
      controller.requests[0].completeError(const FormatException('bad page'));
      await more;
      expect(controller.loadingState.value.data, [1]);
      expect(controller.isLoading, isFalse);
      final retry = controller.onLoadMore();
      controller.requests[1].complete(const Success([2]));
      await retry;
      expect(controller.loadingState.value.data, [1, 2]);
    },
  );

  test(
    'data reload keeps newest result and recovers after thrown failure',
    () async {
      final controller = _DataController();
      addTearDown(controller.onClose);
      final old = controller.queryData();
      final reload = controller.onReload();
      controller.requests[1].complete(const Success(20));
      await reload;
      controller.requests[0].complete(const Success(10));
      await old;
      expect(controller.loadingState.value.data, 20);
      final failing = controller.onReload();
      controller.requests[2].completeError(StateError('bad response'));
      await failing;
      expect(controller.isLoading, isFalse);
      expect(controller.loadingState.value, isA<Error>());
      final retry = controller.onReload();
      controller.requests[3].complete(const Success(30));
      await retry;
      expect(controller.loadingState.value.data, 30);
    },
  );

  test('closed controller does not publish a pending response', () async {
    final controller = _ListController();
    final pending = controller.queryData();
    controller.onDelete();
    controller.requests.single.complete(const Success([1]));
    await pending;
    expect(controller.loadingState.value, isA<Loading>());
    expect(controller.isLoading, isFalse);
  });
}
