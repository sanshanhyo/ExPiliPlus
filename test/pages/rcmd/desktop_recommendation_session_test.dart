import 'dart:async';

import 'package:yuri/pages/rcmd/desktop_recommendation_session.dart';
import 'package:flutter_test/flutter_test.dart';

DesktopRecommendationSession<int> createSession(
  Future<List<int>> Function(int page) fetchPage, {
  void Function()? onChanged,
  int requestLimit = 12,
}) {
  return DesktopRecommendationSession<int>(
    fetchPage: fetchPage,
    itemKey: (item) => '$item',
    onChanged: onChanged ?? () {},
    requestSpacing: Duration.zero,
    requestLimit: requestLimit,
  )..minimumItemCount = 6;
}

void main() {
  test('manual refresh supersedes background paging without overlap', () async {
    final pending = Completer<List<int>>();
    final requests = <int>[];
    final session = createSession((page) async {
      requests.add(page);
      if (page == 1) return pending.future;
      return [requests.length];
    })..minimumItemCount = 1;
    await session.refresh(keepHistory: true);
    final paging = session.fillTo(4);
    final refresh = session.refresh(keepHistory: true);
    expect(requests, [0, 1]);
    pending.complete([2]);
    await Future.wait([paging, refresh]);
    expect(requests, [0, 1, 0]);
    expect(session.items, [3]);
    expect(session.previous(), isTrue);
    expect(session.items, [1]);
  });

  test(
    'in-flight page commits while hidden and resumes the resized viewport',
    () async {
      final response = Completer<List<int>>();
      final requests = <int>[];
      final session = createSession((page) async {
        requests.add(page);
        if (page == 0) return response.future;
        return List.generate(6, (index) => page * 6 + index);
      });
      final pending = session.refresh(keepHistory: true);
      await session.setPrefetchEnabled(false);
      await session.configureViewport(
        columns: 3,
        viewportHeight: 300,
        itemExtent: 150,
      );
      response.complete([0, 1, 2, 3, 4, 5]);
      await pending;
      expect(requests, [0]);
      final batch = session.active;
      expect(batch!.items.length, 6);
      await session.setPrefetchEnabled(true);
      expect(requests, [0, 1]);
      expect(session.active, same(batch));
      expect(session.items, List.generate(12, (i) => i));
    },
  );

  test(
    'hidden scroll and resize events defer one fill without loading churn',
    () async {
      var changes = 0;
      final requests = <int>[];
      final session = createSession((page) async {
        requests.add(page);
        return List.generate(6, (index) => page * 6 + index);
      }, onChanged: () => changes++);
      await session.refresh(keepHistory: true);
      await session.setPrefetchEnabled(false);
      changes = 0;
      for (var i = 0; i < 100; i++) {
        await session.ensureBuffer(nearEnd: true);
      }
      await session.configureViewport(
        columns: 3,
        viewportHeight: 300,
        itemExtent: 150,
      );
      expect(changes, 0);
      expect(session.isLoading, isFalse);
      expect(requests, [0]);

      await session.setPrefetchEnabled(true);
      await session.setPrefetchEnabled(true);
      expect(requests, [0, 1, 2]);
      expect(session.items.length, 18);
      expect(session.isLoading, isFalse);
    },
  );

  test(
    'backgrounding suspends only speculative pages and resumes in order',
    () async {
      final requests = <int>[];
      final session = createSession((page) async {
        requests.add(page);
        return [page * 2, page * 2 + 1];
      });
      await session.setPrefetchEnabled(false);
      await session.refresh(keepHistory: true);
      expect(requests, [0]);
      expect(session.items, [0, 1]);
      await session.setPrefetchEnabled(true);
      expect(requests, [0, 1, 2]);
      expect(session.items, [0, 1, 2, 3, 4, 5]);
      await session.setPrefetchEnabled(false);
      await session.fillTo(9);
      await session.reset();
      await session.setPrefetchEnabled(true);
      expect(requests, [0, 1, 2]);
      expect(session.items, isEmpty);
    },
  );

  test(
    'fills multiple pages in order and publishes the first response early',
    () async {
      final requests = <int>[];
      final visiblePages = <List<int>>[];
      late DesktopRecommendationSession<int> session;
      session = createSession(
        (page) async {
          requests.add(page);
          return [page * 2, page * 2 + 1];
        },
        onChanged: () {
          if (session.isLoading && session.items.isNotEmpty) {
            visiblePages.add(List.of(session.items));
          }
        },
      );

      await session.refresh(keepHistory: true);

      expect(requests, [0, 1, 2]);
      expect(session.items, [0, 1, 2, 3, 4, 5]);
      expect(visiblePages.first, [0, 1]);
      expect(session.active!.nextPage, 3);
      expect(session.isLoading, isFalse);
    },
  );

  test('deduplicates within and across pages without reordering', () async {
    final pages = [
      [3, 1, 3],
      [1, 4, 2],
      [2, 5, 6],
    ];
    final session = createSession((page) async => pages[page]);

    await session.refresh(keepHistory: true);

    expect(session.items, [3, 1, 4, 2, 5, 6]);
  });

  test('stops after two consecutive pages without new videos', () async {
    final requests = <int>[];
    final session = createSession((page) async {
      requests.add(page);
      return [7];
    });

    await session.refresh(keepHistory: true);
    await session.fillTo(20);

    expect(requests, [0, 1, 2]);
    expect(session.items, [7]);
    expect(session.pausedOnEmpty, isTrue);
  });

  test('an explicitly retried empty feed resumes at the next page', () async {
    var retrying = false;
    final requests = <int>[];
    final session = createSession((page) async {
      requests.add(page);
      return retrying ? [page * 2, page * 2 + 1] : [0, 1];
    });

    await session.refresh(keepHistory: true);
    retrying = true;
    await session.retry(keepHistory: true, targetCount: 6);

    expect(requests, [0, 1, 2, 3, 4]);
    expect(session.items, [0, 1, 6, 7, 8, 9]);
    expect(session.pausedOnEmpty, isFalse);
  });

  test(
    'continuing an empty new batch advances beyond its filtered pages',
    () async {
      final requests = <int>[];
      final session = createSession((page) async {
        requests.add(page);
        return page < 2 ? [] : [page];
      })..minimumItemCount = 1;

      await session.refresh(keepHistory: false);
      expect(session.items, isEmpty);
      expect(session.pausedOnEmpty, isTrue);

      await session.retry(keepHistory: false, targetCount: 1);
      expect(requests, [0, 1, 2]);
      expect(session.items, [2]);
      expect(session.pausedOnEmpty, isFalse);
    },
  );

  test(
    'keeps visible items after paging fails and retries the failed page',
    () async {
      var failing = true;
      final requests = <int>[];
      final session = createSession((page) async {
        requests.add(page);
        if (page == 1 && failing) throw StateError('offline');
        return [page * 3, page * 3 + 1, page * 3 + 2];
      });

      await session.refresh(keepHistory: true);
      final visible = session.items;
      expect(session.items, [0, 1, 2]);
      expect(session.error, isA<StateError>());
      expect(session.active!.nextPage, 1);
      await session.fillTo(12);
      expect(requests, [0, 1]);

      failing = false;
      await session.retry(keepHistory: true, targetCount: 6);

      expect(requests, [0, 1, 1]);
      expect(identical(visible, session.items), isTrue);
      expect(session.items, [0, 1, 2, 3, 4, 5]);
      expect(session.error, isNull);
    },
  );

  test(
    'a failed refresh keeps the old batch and retries a fresh batch',
    () async {
      var failRefresh = false;
      var round = 0;
      final requests = <int>[];
      final session = createSession((page) async {
        requests.add(page);
        if (failRefresh) throw StateError('offline');
        return List.generate(6, (index) => round * 10 + index);
      });
      await session.refresh(keepHistory: true);
      final original = session.active;
      original!.scrollOffset = 430;
      failRefresh = true;

      await session.refresh(keepHistory: true);

      expect(identical(original, session.active), isTrue);
      expect(session.active!.scrollOffset, 430);
      expect(session.historyLength, 1);
      failRefresh = false;
      round = 1;
      await session.retry(keepHistory: true, targetCount: 12);

      expect(requests, [0, 0, 0]);
      expect(session.items, [10, 11, 12, 13, 14, 15]);
      expect(session.historyLength, 2);
      expect(session.previous(), isTrue);
      expect(identical(original, session.active), isTrue);
      expect(session.active!.scrollOffset, 430);
    },
  );

  test(
    'history retains five batches and each batch keeps its own cursor',
    () async {
      var round = 0;
      final session = createSession((page) async {
        return List.generate(6, (index) => round * 100 + page * 6 + index);
      });
      for (round = 0; round < 7; round++) {
        await session.refresh(keepHistory: true);
      }

      expect(session.historyLength, 5);
      expect(session.items.first, 600);
      session.active!.scrollOffset = 570;
      expect(session.previous(), isTrue);
      expect(session.items.first, 500);
      expect(session.active!.nextPage, 1);
      expect(session.next(), isTrue);
      expect(session.active!.scrollOffset, 570);
      for (var index = 0; index < 4; index++) {
        expect(session.previous(), isTrue);
      }
      expect(session.items.first, 200);
      expect(session.previous(), isFalse);
    },
  );

  test('refreshing from history replaces the forward branch', () async {
    var round = 0;
    final session = createSession((page) async => [round])
      ..minimumItemCount = 1;
    for (round = 0; round < 3; round++) {
      await session.refresh(keepHistory: true);
    }
    session.previous();
    expect(session.items, [1]);
    round = 8;

    await session.refresh(keepHistory: true);

    expect(session.items, [8]);
    expect(session.historyLength, 3);
    expect(session.canGoForward, isFalse);
    session.previous();
    expect(session.items, [1]);
    session.next();
    expect(session.items, [8]);
  });

  test('disabling saved recommendations discards browsing history', () async {
    var round = 0;
    final session = createSession((page) async => [round])
      ..minimumItemCount = 1;
    await session.refresh(keepHistory: true);
    round++;
    await session.refresh(keepHistory: true);
    expect(session.canGoBack, isTrue);

    session.keepOnlyCurrentBatch();
    expect(session.historyLength, 1);
    expect(session.canGoBack, isFalse);
    round++;
    await session.refresh(keepHistory: false);
    expect(session.items, [2]);
    expect(session.historyLength, 1);
  });

  test(
    'overlapping load requests do not issue a second network request',
    () async {
      final response = Completer<List<int>>();
      var requests = 0;
      final session = createSession((page) {
        requests++;
        return response.future;
      })..minimumItemCount = 1;
      final first = session.refresh(keepHistory: true);

      await session.refresh(keepHistory: true);
      await session.fillTo(6);
      expect(requests, 1);
      response.complete([1]);
      await first;
      expect(session.items, [1]);
    },
  );

  test('disabling history takes effect during an in-flight refresh', () async {
    final response = Completer<List<int>>();
    var refreshing = false;
    final session = createSession(
      (page) => refreshing ? response.future : Future.value([0]),
    )..minimumItemCount = 1;
    await session.refresh(keepHistory: true);
    refreshing = true;
    final refresh = session.refresh(keepHistory: true);

    session.setHistoryEnabled(false);
    response.complete([1]);
    await refresh;

    expect(session.items, [1]);
    expect(session.historyLength, 1);
    expect(session.canGoBack, isFalse);
    session.setHistoryEnabled(true);
    await session.refresh(keepHistory: true);
    expect(session.historyLength, 2);
  });

  test(
    'reset discards an in-flight response and waits before changing source',
    () async {
      final oldResponse = Completer<List<int>>();
      var source = 'old';
      final requests = <String>[];
      final session = createSession((page) {
        requests.add(source);
        return source == 'old' ? oldResponse.future : Future.value([9]);
      })..minimumItemCount = 1;
      final oldLoad = session.refresh(keepHistory: true);
      source = 'new';
      final reset = session.reset();

      expect(session.items, isEmpty);
      expect(session.isLoading, isTrue);
      oldResponse.complete([1]);
      await oldLoad;
      await reset;
      await session.refresh(keepHistory: true);

      expect(requests, ['old', 'new']);
      expect(session.items, [9]);
      expect(session.historyLength, 1);
    },
  );

  test('request cap bounds an operation while allowing later paging', () async {
    var requests = 0;
    final session = createSession((page) async {
      requests++;
      return [page];
    }, requestLimit: 3)..minimumItemCount = 10;

    await session.refresh(keepHistory: true);
    expect(requests, 3);
    expect(session.items, [0, 1, 2]);
    expect(session.pausedOnLimit, isTrue);
    await session.fillTo(10);
    expect(requests, 6);
    expect(session.items, [0, 1, 2, 3, 4, 5]);
    expect(session.pausedOnEmpty, isFalse);
  });

  test(
    'a removed item does not reappear in a later page of the same batch',
    () async {
      final pages = [
        [0, 1, 2, 3, 4, 5],
        [2, 6, 7, 8],
      ];
      final session = createSession((page) async => pages[page]);
      await session.refresh(keepHistory: true);
      session.items.remove(2);

      await session.fillTo(8);

      expect(session.items, [0, 1, 3, 4, 5, 6, 7, 8]);
    },
  );

  test(
    'disposing while a request is in flight discards its response',
    () async {
      final response = Completer<List<int>>();
      var changes = 0;
      final session = createSession(
        (page) => response.future,
        onChanged: () => changes++,
      );
      final load = session.refresh(keepHistory: true);
      session.dispose();
      final changesBeforeCompletion = changes;
      response.complete([0, 1, 2, 3, 4, 5]);

      await load;

      expect(session.items, isEmpty);
      expect(changes, changesBeforeCompletion);
      expect(session.historyLength, 0);
      expect(session.active, isNull);
    },
  );

  test(
    'viewport capacity can grow while the first page is in flight',
    () async {
      final firstResponse = Completer<List<int>>();
      final requests = <int>[];
      final session = createSession((page) {
        requests.add(page);
        return page == 0 ? firstResponse.future : Future.value([page]);
      })..minimumItemCount = 1;
      final load = session.refresh(keepHistory: true);
      session.minimumItemCount = 4;
      firstResponse.complete([0]);

      await load;

      expect(requests, [0, 1, 2, 3]);
      expect(session.items, [0, 1, 2, 3]);
    },
  );

  test(
    'a wholly empty initial response is bounded and can be refreshed',
    () async {
      var requests = 0;
      var empty = true;
      final session = createSession((page) async {
        requests++;
        return empty ? [] : [1, 2, 3, 4, 5, 6];
      });
      await session.refresh(keepHistory: true);
      expect(requests, 2);
      expect(session.items, isEmpty);
      expect(session.pausedOnEmpty, isTrue);
      empty = false;

      await session.retry(keepHistory: true, targetCount: 6);

      expect(requests, 3);
      expect(session.items, [1, 2, 3, 4, 5, 6]);
    },
  );
}
