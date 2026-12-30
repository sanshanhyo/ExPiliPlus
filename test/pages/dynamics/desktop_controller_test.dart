import 'dart:async';
import 'dart:typed_data';

import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/dynamics/result.dart';
import 'package:yuri/pages/dynamics/desktop_controller.dart';
import 'package:yuri/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

DynamicsDataModel _page(
  List<String> ids, {
  String? offset,
  bool hasMore = false,
}) => DynamicsDataModel.fromJson({'has_more': hasMore, 'offset': offset})
  ..items = ids.map((id) => DynamicItemModel.fromJson({'id_str': id})).toList();

List<String> _ids(DesktopDynamicsController controller) => controller
    .loadingState
    .value
    .dataOrNull!
    .map((item) => item.idStr.toString())
    .toList();

DesktopDynamicsController _controller(DesktopDynamicsLoader loader) =>
    DesktopDynamicsController(
      loader: loader,
      bannedMids: () => {},
      clearUnread: () {},
      accountMid: () => 0,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    GStorage.setting = await Hive.openBox<dynamic>(
      'setting',
      bytes: Uint8List(0),
    );
  });
  tearDownAll(Hive.close);

  test(
    'all updates and pagination retain server order and remove repeats',
    () async {
      final requests = <(int, String?)>[];
      final controller = _controller((mid, offset, banned) async {
        requests.add((mid, offset));
        return offset == null
            ? Success(_page(['a', 'b'], offset: 'next', hasMore: true))
            : Success(_page(['b', 'c']));
      });
      addTearDown(controller.onClose);

      await controller.queryData();
      await controller.onLoadMore();
      await controller.onLoadMore();

      expect(requests, [(-1, null), (-1, 'next')]);
      expect(_ids(controller), ['a', 'b', 'c']);
      expect(controller.isEnd, isTrue);
    },
  );

  test(
    'publishes appends without rescanning or replacing desktop rows',
    () async {
      final controller = _controller((mid, offset, banned) async {
        return switch (offset) {
          null => Success(_page(['a', 'b'], offset: '1', hasMore: true)),
          '1' => Success(_page(['b', 'c'], offset: '2', hasMore: true)),
          _ => Success(_page(['c'])),
        };
      });
      addTearDown(controller.onClose);
      await controller.queryData();
      final first = controller.loadingState.value.data;
      final lengths = <int>[];
      final subscription = controller.loadingState.listen(
        (state) => lengths.add(state.data!.length),
      );
      addTearDown(subscription.cancel);
      await controller.onLoadMore();
      await controller.onLoadMore();
      expect(controller.loadingState.value.data, same(first));
      expect(_ids(controller), ['a', 'b', 'c']);
      expect(lengths, [3, 3]);
      expect(controller.isEnd, isTrue);
    },
  );

  test(
    'rapid author changes discard stale results and skip intermediate authors',
    () async {
      final first = Completer<LoadingState<DynamicsDataModel>>();
      final requests = <int>[];
      final controller = _controller((mid, offset, banned) {
        requests.add(mid);
        return mid == -1
            ? first.future
            : Future.value(Success(_page(['author-$mid'])));
      });
      addTearDown(controller.onClose);

      final initial = controller.queryData();
      final authorA = controller.selectAuthor(101);
      final authorB = controller.selectAuthor(202);
      expect(controller.selectedMid, 202);
      expect(controller.loadingState.value, isA<Loading>());

      first.complete(Success(_page(['stale'])));
      await Future.wait([initial, authorA, authorB]);

      expect(requests, [-1, 202]);
      expect(_ids(controller), ['author-202']);
      expect(controller.desktopLoading.value, isFalse);
    },
  );

  test(
    'refresh failure preserves the current feed and retry replaces it',
    () async {
      var count = 0;
      final controller = _controller((mid, offset, banned) async {
        count++;
        if (count == 2) return const Error('network unavailable');
        return Success(_page(['batch-$count']));
      });
      addTearDown(controller.onClose);

      await controller.queryData();
      await controller.onRefresh();
      expect(_ids(controller), ['batch-1']);
      expect(controller.desktopError.value, 'network unavailable');
      expect(controller.desktopLoading.value, isFalse);

      await controller.onRefresh();
      expect(_ids(controller), ['batch-3']);
      expect(controller.desktopError.value, isNull);
    },
  );

  test(
    'an initial error can be retried without retaining an old author',
    () async {
      final controller = _controller((mid, offset, banned) async {
        return mid == -1
            ? const Error('not available')
            : Success(_page(['author-$mid']));
      });
      addTearDown(controller.onClose);

      await controller.queryData();
      expect(controller.loadingState.value, isA<Error>());
      await controller.selectAuthor(123);
      expect(_ids(controller), ['author-123']);
      expect(controller.desktopError.value, isNull);
    },
  );

  test('concurrent load requests share a single request', () async {
    final pending = Completer<LoadingState<DynamicsDataModel>>();
    var requests = 0;
    final controller = _controller((mid, offset, banned) {
      requests++;
      return pending.future;
    });
    addTearDown(controller.onClose);

    final initial = controller.queryData();
    final moreA = controller.onLoadMore();
    final moreB = controller.onLoadMore();
    pending.complete(Success(_page(['a'])));
    await Future.wait([initial, moreA, moreB]);
    expect(requests, 1);
  });

  test(
    'repeated paging cursors stop loading even if the server claims more',
    () async {
      final controller = _controller((mid, offset, banned) async {
        return Success(_page(['a'], offset: 'same', hasMore: true));
      });
      addTearDown(controller.onClose);

      await controller.queryData();
      expect(controller.isEnd, isFalse);
      await controller.onLoadMore();
      expect(controller.isEnd, isTrue);
      expect(_ids(controller), ['a']);
    },
  );

  test(
    'stalled pages wait for manual retry using the last valid cursor',
    () async {
      final offsets = <String?>[];
      final controller = _controller((mid, offset, banned) async {
        offsets.add(offset);
        return switch (offsets.length) {
          1 => Success(_page(['a'], offset: 'next', hasMore: true)),
          2 => Success(_page([], offset: 'next', hasMore: true)),
          3 => Success(_page([], hasMore: true)),
          _ => Success(_page(['a', 'b'])),
        };
      });
      addTearDown(controller.onClose);
      await controller.queryData();
      await controller.onLoadMore();
      expect(controller.desktopCursorStalled, isTrue);
      await controller.onLoadMore();
      expect(offsets, [null, 'next']);
      await controller.desktopRetry();
      expect(controller.desktopCursorStalled, isTrue);
      await controller.desktopRetry();
      expect(offsets, [null, 'next', 'next', 'next']);
      expect(_ids(controller), ['a', 'b']);
      expect(controller.desktopCursorStalled, isFalse);
      expect(controller.isEnd, isTrue);
    },
  );

  test(
    'account changes return to the mixed feed and discard scoped content',
    () async {
      final controller = _controller((mid, offset, banned) async {
        return Success(_page(['author-$mid']));
      });
      addTearDown(controller.onClose);

      await controller.selectAuthor(123);
      controller.onChangeAccount(true);
      await controller.queryData();
      expect(controller.selectedMid, -1);
      expect(_ids(controller), ['author--1']);
    },
  );

  test(
    'a paging failure pauses automatic loading and retries its cursor',
    () async {
      final offsets = <String?>[];
      var fail = true;
      final controller = _controller((mid, offset, banned) async {
        offsets.add(offset);
        if (offset == null) {
          return Success(_page(['a'], offset: 'next', hasMore: true));
        }
        if (fail) return const Error('retry paging');
        return Success(_page(['b']));
      });
      addTearDown(controller.onClose);

      await controller.queryData();
      await controller.onLoadMore();
      await controller.onLoadMore();
      expect(offsets, [null, 'next']);
      expect(_ids(controller), ['a']);

      fail = false;
      await controller.desktopRetry();
      expect(offsets, [null, 'next', 'next']);
      expect(_ids(controller), ['a', 'b']);
      expect(controller.desktopError.value, isNull);
    },
  );

  test(
    'a failed refresh restores the old cursor and retries a fresh page',
    () async {
      final offsets = <String?>[];
      var fail = false;
      final controller = _controller((mid, offset, banned) async {
        offsets.add(offset);
        if (fail) return const Error('retry refresh');
        return Success(_page(['a'], offset: 'next', hasMore: true));
      });
      addTearDown(controller.onClose);

      await controller.queryData();
      fail = true;
      await controller.onRefresh();
      expect(controller.offset, 'next');
      expect(controller.page, 2);
      expect(controller.isEnd, isFalse);

      fail = false;
      await controller.desktopRetry();
      expect(offsets, [null, null, null]);
      expect(_ids(controller), ['a']);
    },
  );
}
