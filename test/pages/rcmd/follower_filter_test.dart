import 'dart:async';

import 'package:yuri/features/recommendations/recommendation_repository.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/rcmd_source.dart';
import 'package:yuri/models/model_rec_video_item.dart';
import 'package:yuri/models/model_video.dart';
import 'package:yuri/pages/rcmd/controller.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:flutter_test/flutter_test.dart';

class _Owner extends BaseOwner {
  _Owner(int? mid) {
    this.mid = mid;
    name = 'Uploader';
  }
}

class _RcmdVideo extends BaseRcmdVideoItemModel {}

class _Video extends BaseVideoItemModel {
  _Video(int? mid, {bool followed = false}) {
    owner = _Owner(mid);
    isFollowed = followed;
    title = 'Video';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  RcmdController controller({
    required RecommendationPageFetcher fetch,
    RecommendationFollowerLookup? lookup,
    RcmdSource source = RcmdSource.web,
    int minimum = 1000,
    bool retain = false,
  }) {
    final value =
        RcmdController(
            useDesktopFeed: false,
            fetchPage: fetch,
            lookupFollowers: lookup ?? (mids, {timeout}) async => {},
            source: source,
            minUpFollowerCount: minimum,
          )
          ..page = 0
          ..enableSaveLastData = retain
          ..savedRcmdTip = true;
    addTearDown(value.onClose);
    return value;
  }

  List<int?> mids(RcmdController controller) => controller
      .loadingState
      .value
      .dataOrNull!
      .map((item) => item.owner.mid)
      .toList();

  test('desktop keys reuse AIDs and keep fallback namespaces distinct', () {
    final items = [
      _RcmdVideo()..aid = 1100000000000001,
      _RcmdVideo()
        ..aid = 1100000000000001
        ..bvid = 'different',
      _RcmdVideo()
        ..aid = 0
        ..bvid = '1100000000000001',
      _RcmdVideo()..uri = '1100000000000001',
      _RcmdVideo()
        ..aid = -1
        ..bvid = ''
        ..uri = '',
    ];
    expect(items.map(RecommendationRepository.itemKey), [
      1100000000000001,
      1100000000000001,
      'bv:1100000000000001',
      'uri:1100000000000001',
      null,
    ]);
  });

  testWidgets('desktop publishes each list change once and status separately', (
    tester,
  ) async {
    var calls = 0;
    final value = RcmdController(
      useDesktopFeed: true,
      source: RcmdSource.app,
      minUpFollowerCount: 0,
      fetchPage: (_, page) async {
        if (++calls == 3) return const Error('offline');
        return Success(List.generate(30, (index) => _Video(calls)));
      },
    )..enableSaveLastData = true;
    addTearDown(value.onClose);
    final lengths = <int>[];
    final subscription = value.loadingState.listen((state) {
      if (state.dataOrNull case final items?) lengths.add(items.length);
    });
    addTearDown(subscription.cancel);
    value.onInit();
    await tester.pump();
    expect(lengths, [30]);
    final firstBatch = value.loadingState.value.data;
    final paging = value.ensureDesktopBuffer();
    expect(value.desktopLoading.value, isTrue);
    await tester.pump(const Duration(milliseconds: 300));
    await paging;
    expect(value.desktopLoading.value, isFalse);
    expect(value.loadingState.value.data, same(firstBatch));
    expect(lengths, [30, 60]);

    final failed = value.onRefresh();
    expect(value.desktopRefreshing.value, isTrue);
    await tester.pump(const Duration(milliseconds: 300));
    await failed;
    expect(value.desktopRefreshing.value, isFalse);
    expect(value.desktopErrorText('fallback'), 'offline');
    expect(lengths, [30, 60]);

    final retry = value.desktopRetry();
    await tester.pump(const Duration(milliseconds: 300));
    await retry;
    value.desktopPrevious();
    expect(value.loadingState.value.data, same(firstBatch));
    value.desktopNext();
    expect(lengths, [30, 60, 30, 60, 30]);
  });

  testWidgets(
    'recommendation identity change discards history and a late page',
    (tester) async {
      var account = 1;
      var calls = 0;
      final pending = Completer<LoadingState<List<BaseVideoItemModel>>>();
      final value = RcmdController(
        useDesktopFeed: true,
        source: RcmdSource.app,
        minUpFollowerCount: 0,
        fetchPage: (_, page) async {
          calls++;
          if (calls == 3) return pending.future;
          return Success(List.generate(30, (index) => _Video(account)));
        },
      )..enableSaveLastData = true;
      addTearDown(value.onClose);
      value.onInit();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final another = value.onRefresh();
      await tester.pump(const Duration(milliseconds: 300));
      await another;
      expect(value.desktopCanGoBack.value, isTrue);
      final old = value.onRefresh();
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls, 3);
      account = 2;
      Accounts.recommendRevision.value++;
      expect(value.desktopCanGoBack.value, isFalse);
      expect(value.loadingState.value.dataOrNull, isNull);
      pending.complete(Success([_Video(1)]));
      await old;
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(value.desktopCanGoBack.value, isFalse);
      expect(mids(value), everyElement(2));
      expect(value.page, 1);
    },
  );

  for (final source in RcmdSource.values) {
    test(
      'filters known counts on $source and preserves unknown uploaders',
      () async {
        final requests = <(RcmdSource, int)>[];
        final lookupMids = <int>{};
        final value = controller(
          source: source,
          fetch: (source, page) async {
            requests.add((source, page));
            return Success([
              _Video(1),
              _Video(2, followed: true),
              _Video(3),
              _Video(4),
              _Video(5),
              _Video(null),
              _Video(-1),
            ]);
          },
          lookup: (uids, {timeout}) async {
            lookupMids.addAll(uids);
            expect(timeout, lessThanOrEqualTo(const Duration(seconds: 2)));
            return {1: 0, 2: 999, 3: 1000, 4: 1001};
          },
        );

        await value.queryData();

        expect(requests, [(source, 0)]);
        expect(lookupMids, {1, 2, 3, 4, 5});
        expect(mids(value), [3, 4, 5, null, -1]);
        expect(value.page, 1);
        expect(value.isLoading, isFalse);
      },
    );
  }

  test(
    'disabled threshold makes no statistics queries and retains old results',
    () async {
      var calls = 0;
      var lookupCalls = 0;
      final value = controller(
        minimum: 0,
        retain: true,
        fetch: (source, page) async => Success([_Video(++calls)]),
        lookup: (uids, {timeout}) async {
          lookupCalls++;
          return {};
        },
      );

      await value.queryData();
      await value.onRefresh();

      expect(calls, 2);
      expect(lookupCalls, 0);
      expect(mids(value), [2, 1]);
      expect(value.lastRefreshAt, 1);
    },
  );

  test('a failed statistics query retains videos and clears loading', () async {
    final value = controller(
      fetch: (source, page) async => Success([_Video(1)]),
      lookup: (uids, {timeout}) async => throw StateError('unavailable'),
    );

    await value.queryData();

    expect(mids(value), [1]);
    expect(value.isLoading, isFalse);
    expect(value.followerFilterPaused, isFalse);
  });

  test('empty filtered batches consume three pages and require an explicit next batch', () async {
    final requested = <int>[];
    final value = controller(
      fetch: (source, page) async {
        requested.add(page);
        return Success([_Video(page < 3 ? 1 : 2)]);
      },
      lookup: (uids, {timeout}) async => {1: 999, 2: 1000},
    );

    await value.queryData();
    expect(requested, [0, 1, 2]);
    expect(mids(value), isEmpty);
    expect(value.page, 3);
    expect(value.followerFilterPaused, isTrue);

    await value.onLoadMore();
    expect(requested, [0, 1, 2]);

    await value.loadNextRecommendations();
    expect(requested, [0, 1, 2, 3]);
    expect(mids(value), [2]);
    expect(value.page, 4);
    expect(value.followerFilterPaused, isFalse);
  });

  test(
    'pages emptied by earlier filters also advance within the refill limit',
    () async {
      final requested = <int>[];
      final value = controller(
        fetch: (source, page) async {
          requested.add(page);
          return const Success([]);
        },
        lookup: (uids, {timeout}) => throw StateError('empty-page lookup'),
      );

      await value.queryData();
      expect(requested, [0, 1, 2]);
      expect(value.page, 3);
      expect(value.followerFilterPaused, isTrue);
    },
  );

  test(
    'disabled filtering keeps the previous single empty-page behavior',
    () async {
      final requested = <int>[];
      final value = controller(
        minimum: 0,
        fetch: (source, page) async {
          requested.add(page);
          return const Success([]);
        },
      );

      await value.queryData();
      expect(requested, [0]);
      expect(value.page, 0);
      expect(value.followerFilterPaused, isFalse);
    },
  );

  test(
    'refill stops at the first page with a surviving recommendation',
    () async {
      final requested = <int>[];
      final timeouts = <Duration>[];
      final value = controller(
        fetch: (source, page) async {
          requested.add(page);
          return Success([_Video(page + 1)]);
        },
        lookup: (uids, {timeout}) async {
          timeouts.add(timeout!);
          return {1: 0, 2: 1000};
        },
      );

      await value.queryData();
      expect(requested, [0, 1]);
      expect(mids(value), [2]);
      expect(value.page, 2);
      expect(timeouts[1], lessThanOrEqualTo(timeouts[0]));
    },
  );

  test('an exhausted append preserves existing cards and resumes at the consumed page', () async {
    final requested = <int>[];
    final value = controller(
      fetch: (source, page) async {
        requested.add(page);
        return Success([_Video(page == 0 || page == 4 ? 2 : 1)]);
      },
      lookup: (uids, {timeout}) async => {1: 0, 2: 1000},
    );

    await value.queryData();
    await value.onLoadMore();
    expect(requested, [0, 1, 2, 3]);
    expect(mids(value), [2]);
    expect(value.page, 4);
    expect(value.followerFilterPaused, isTrue);

    await value.loadNextRecommendations();
    expect(requested, [0, 1, 2, 3, 4]);
    expect(mids(value), [2, 2]);
    expect(value.followerFilterPaused, isFalse);
  });

  test(
    'retained recommendations are filtered again before being appended',
    () async {
      var requests = 0;
      var countsAvailable = false;
      final value = controller(
        retain: true,
        fetch: (source, page) async => Success([_Video(++requests)]),
        lookup: (uids, {timeout}) async =>
            countsAvailable ? {1: 0, 2: 1000} : {},
      );

      await value.queryData();
      expect(mids(value), [1]);
      countsAvailable = true;
      await value.onRefresh();
      expect(mids(value), [2]);
      expect(value.lastRefreshAt, isNull);
    },
  );

  test(
    'threshold updates discard retained cards and an older in-flight response',
    () async {
      final oldResponse = Completer<LoadingState<List<BaseVideoItemModel>>>();
      var requests = 0;
      final lookedUp = <int>[];
      final value = controller(
        minimum: 0,
        retain: true,
        fetch: (source, page) async {
          requests++;
          if (requests == 1) return oldResponse.future;
          return Success([_Video(3)]);
        },
        lookup: (uids, {timeout}) async {
          lookedUp.addAll(uids);
          return {1: 0, 2: 1000, 3: 1000};
        },
      );
      value.loadingState.value = Success([_Video(1)]);
      value.lastRefreshAt = 1;

      final oldRequest = value.queryData(false);
      final updated = value.applyFollowerThreshold(1000);
      expect(value.loadingState.value, isA<Loading>());
      expect(value.lastRefreshAt, isNull);
      expect(requests, 1);
      oldResponse.complete(Success([_Video(2)]));
      await Future.wait([oldRequest, updated]);

      expect(requests, 2);
      expect(lookedUp, [3]);
      expect(mids(value), [3]);
      expect(value.page, 1);
    },
  );

  test(
    'rapid threshold updates only launch the latest queued refresh',
    () async {
      final oldResponse = Completer<LoadingState<List<BaseVideoItemModel>>>();
      var requests = 0;
      var lookupCalls = 0;
      final value = controller(
        minimum: 0,
        fetch: (source, page) async {
          requests++;
          if (requests == 1) return oldResponse.future;
          return Success([_Video(2)]);
        },
        lookup: (uids, {timeout}) async {
          lookupCalls++;
          return {};
        },
      );
      final oldRequest = value.queryData();
      final first = value.applyFollowerThreshold(1000);
      final second = value.applyFollowerThreshold(2000);
      final latest = value.applyFollowerThreshold(0);
      oldResponse.complete(Success([_Video(1)]));
      await Future.wait([oldRequest, first, second, latest]);

      expect(requests, 2);
      expect(lookupCalls, 0);
      expect(mids(value), [2]);
    },
  );

  test('a threshold change also discards a pending follower lookup', () async {
    final lookupStarted = Completer<void>();
    final oldCounts = Completer<Map<int, int>>();
    var requests = 0;
    final value = controller(
      fetch: (source, page) async => Success([_Video(++requests)]),
      lookup: (uids, {timeout}) async {
        if (uids.contains(1)) {
          lookupStarted.complete();
          return oldCounts.future;
        }
        return {2: 2000};
      },
    );

    final oldRequest = value.queryData();
    await lookupStarted.future;
    final updated = value.applyFollowerThreshold(2000);
    expect(value.loadingState.value, isA<Loading>());
    oldCounts.complete({1: 1000});
    await Future.wait([oldRequest, updated]);

    expect(requests, 2);
    expect(mids(value), [2]);
    expect(value.lastRefreshAt, isNull);
  });

  test(
    'source changes ignore old responses and do not retain the other source',
    () async {
      final oldResponse = Completer<LoadingState<List<BaseVideoItemModel>>>();
      final requests = <(RcmdSource, int)>[];
      final value = controller(
        source: RcmdSource.app,
        minimum: 0,
        retain: true,
        fetch: (source, page) async {
          requests.add((source, page));
          if (source == RcmdSource.app) return oldResponse.future;
          return Success([_Video(3)]);
        },
      );
      value.loadingState.value = Success([_Video(1)]);
      final oldRequest = value.queryData();
      value.rcmdSource = RcmdSource.desktop;
      final reloaded = value.onReload();
      oldResponse.complete(Success([_Video(2)]));
      await Future.wait([oldRequest, reloaded]);

      expect(requests, [(RcmdSource.app, 0), (RcmdSource.desktop, 0)]);
      expect(mids(value), [3]);
      expect(value.lastRefreshAt, isNull);
    },
  );

  test('an initial feed error is visible even when retaining previous results is enabled', () async {
    var failing = true;
    final value = controller(
      retain: true,
      fetch: (source, page) async =>
          failing ? const Error('network unavailable') : Success([_Video(1)]),
    );

    await value.onReload();
    expect(value.loadingState.value, const Error('network unavailable'));
    expect(value.isLoading, isFalse);
    failing = false;
    await value.onReload();
    expect(mids(value), [1]);
  });

  test(
    'a failed refresh preserves a previous usable list and clears loading',
    () async {
      var failing = false;
      final value = controller(
        minimum: 0,
        retain: true,
        fetch: (source, page) async {
          if (failing) throw StateError('network unavailable');
          return Success([_Video(1)]);
        },
      );

      await value.queryData();
      failing = true;
      await value.onRefresh();
      expect(mids(value), [1]);
      expect(value.isLoading, isFalse);
    },
  );

  test('closing a controller discards its pending response', () async {
    final pending = Completer<LoadingState<List<BaseVideoItemModel>>>();
    final value = RcmdController(
      useDesktopFeed: false,
      source: RcmdSource.web,
      minUpFollowerCount: 0,
      fetchPage: (source, page) => pending.future,
      lookupFollowers: (uids, {timeout}) async => {},
    )..page = 0;

    final request = value.queryData();
    value.onClose();
    pending.complete(Success([_Video(1)]));
    await request;

    expect(value.loadingState.value, isA<Loading>());
    expect(value.isLoading, isFalse);
  });

  test(
    'desktop feed honors the same threshold across continued batches',
    () async {
      final requested = <int>[];
      final value = RcmdController(
        useDesktopFeed: true,
        source: RcmdSource.web,
        minUpFollowerCount: 1000,
        fetchPage: (source, page) async {
          requested.add(page);
          return Success([
            _Video(page < 2 ? 1 : 2)..aid = page < 2 ? 1 : 2,
          ]);
        },
        lookupFollowers: (uids, {timeout}) async => {1: 99, 2: 1000},
      )..enableSaveLastData = false;
      addTearDown(value.onClose);

      await value.onRefresh();
      expect(mids(value), isEmpty);
      expect(value.desktopFollowerFilterPaused, isTrue);
      expect(requested, [0, 1]);

      await value.desktopRetry();
      expect(mids(value), [2]);
      expect(requested, [0, 1, 2, 3, 4]);
    },
  );
}
