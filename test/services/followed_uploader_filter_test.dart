import 'dart:async';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/services/followed_uploader_filter.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _drain() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late Object account;
  late Set<int> targets;
  late DateTime now;
  late FollowedUploaderFilter filter;

  FollowedUploaderScope scope() =>
      FollowedUploaderScope(account: account, targets: targets);

  setUp(() {
    account = Object();
    targets = {42};
    now = DateTime.utc(2026, 12, 12);
  });
  tearDown(() => filter.dispose());

  test('empty list and signed-out scope make no requests', () async {
    var calls = 0;
    Object? activeAccount = account;
    filter = FollowedUploaderFilter(
      scope: () =>
          FollowedUploaderScope(account: activeAccount, targets: targets),
      fetch: (_, _, _) async {
        calls++;
        return const VisibleFollowingPage([42], total: 1);
      },
    );
    targets = {};
    filter.observe([1, 2, 3]);
    await _drain();
    expect(calls, 0);
    targets = {42};
    activeAccount = null;
    filter.refresh();
    await _drain();
    expect(calls, 0);
    expect(filter.isHidden(1), false);
  });

  test(
    'only precise returned UID matches, never the author UID itself',
    () async {
      filter = FollowedUploaderFilter(
        scope: scope,
        fetch: (mid, _, _) async => VisibleFollowingPage(
          mid == 1 ? [42] : [142, 420],
          total: mid == 1 ? 1 : 2,
        ),
      )..observe([1, 2, 42, 0, -1]);
      expect(filter.isHidden(1), false, reason: 'Cold results remain visible.');
      await _drain();
      expect(filter.isHidden(1), true);
      expect(filter.isHidden(2), false);
      expect(filter.isHidden(42), false);
    },
  );

  test('second visible page can match but never scans past 100', () async {
    final pages = <int>[];
    filter = FollowedUploaderFilter(
      scope: scope,
      fetch: (_, page, _) async {
        pages.add(page);
        return VisibleFollowingPage(
          page == 1 ? List.generate(50, (i) => i + 100) : [42],
          total: 999,
        );
      },
    )..observe([1]);
    await _drain();
    expect(pages, [1, 2]);
    expect(filter.isHidden(1), true);
  });

  test(
    'unavailable, failed, truncated and incomplete results stay visible',
    () async {
      final calls = <int, int>{};
      filter = FollowedUploaderFilter(
        scope: scope,
        now: () => now,
        fetch: (mid, _, _) async {
          calls.update(mid, (value) => value + 1, ifAbsent: () => 1);
          return switch (mid) {
            1 => null,
            2 => throw StateError('privacy or transport failure'),
            3 => VisibleFollowingPage(
              List.generate(50, (i) => i + 100),
              total: 500,
            ),
            _ => const VisibleFollowingPage([100], total: 200),
          };
        },
      )..observe([1, 2, 3, 4]);
      await _drain();
      expect([1, 2, 3, 4].any(filter.isHidden), false);
      expect(calls[3], 2);
      now = now.add(const Duration(seconds: 31));
      filter.refresh();
      await _drain();
      expect(calls[1], 2, reason: 'Unknown is not cached as a known negative.');
      expect(calls[3], 4);
    },
  );

  test(
    'completed positive and negative checks share bounded TTL cache',
    () async {
      var calls = 0;
      filter = FollowedUploaderFilter(
        scope: scope,
        now: () => now,
        maxCacheEntries: 2,
        fetch: (mid, _, _) async {
          calls++;
          return VisibleFollowingPage(
            mid == 1 ? [42] : [],
            total: mid == 1 ? 1 : 0,
          );
        },
      )..observe([1, 2]);
      await _drain();
      filter.refresh();
      await _drain();
      expect(calls, 2);
      expect(filter.isHidden(1), true);
      now = now.add(const Duration(minutes: 31));
      filter.refresh();
      await _drain();
      expect(calls, 4);
    },
  );

  test('clearing or replacing targets cannot publish old results', () async {
    final delayed = Completer<VisibleFollowingPage?>();
    filter = FollowedUploaderFilter(
      scope: scope,
      fetch: (_, _, _) => delayed.future,
    )..observe([1]);
    targets = {};
    filter.refresh();
    delayed.complete(const VisibleFollowingPage([42], total: 1));
    await _drain();
    expect(filter.isHidden(1), false);
    targets = {43};
    expect(filter.isHidden(1), false);
  });

  test(
    'account replacement clears matches and rejects old account responses',
    () async {
      var calls = 0;
      final delayed = Completer<VisibleFollowingPage?>();
      filter = FollowedUploaderFilter(
        scope: scope,
        fetch: (_, _, _) {
          calls++;
          return delayed.future;
        },
      )..observe([1]);
      account = Object();
      expect(filter.isHidden(1), false);
      delayed.complete(const VisibleFollowingPage([42], total: 1));
      await _drain();
      expect(filter.isHidden(1), false);
      expect(calls, 1);
    },
  );

  test(
    'overlapping visible rows share requests until the final observer leaves',
    () async {
      var calls = 0;
      final delayed = Completer<VisibleFollowingPage?>();
      late CancelToken token;
      filter =
          FollowedUploaderFilter(
              scope: scope,
              fetch: (_, _, current) {
                calls++;
                token = current;
                return delayed.future;
              },
            )
            ..observe([1, 1])
            ..observe([1]);
      expect(calls, 1);
      filter.unobserve([1]);
      expect(token.isCancelled, false);
      filter.unobserve([1]);
      expect(token.isCancelled, true);
      delayed.complete(const VisibleFollowingPage([42], total: 1));
      await _drain();
      expect(filter.isHidden(1), false);
    },
  );

  test(
    'leaving the screen removes queued authors before network starts',
    () async {
      final requested = <int>[];
      final delayed = Completer<VisibleFollowingPage?>();
      filter =
          FollowedUploaderFilter(
              scope: scope,
              maxConcurrent: 1,
              fetch: (mid, _, _) {
                requested.add(mid);
                return mid == 1 ? delayed.future : Future.value(null);
              },
            )
            ..observe([1, 2, 3])
            ..unobserve([2, 3]);
      delayed.complete(null);
      await _drain();
      expect(requested, [1]);
    },
  );

  test(
    'pending queue and concurrency remain bounded under a 500 author burst',
    () async {
      var calls = 0;
      var active = 0;
      var peak = 0;
      final completions = <Completer<VisibleFollowingPage?>>[];
      filter = FollowedUploaderFilter(
        scope: scope,
        fetch: (_, _, _) async {
          calls++;
          active++;
          if (active > peak) peak = active;
          final completer = Completer<VisibleFollowingPage?>();
          completions.add(completer);
          final value = await completer.future;
          active--;
          return value;
        },
      )..observe(Iterable.generate(500, (i) => i + 1));
      expect(calls, 2);
      for (var i = 0; i < 32; i++) {
        while (completions.length <= i) {
          await _drain();
        }
        completions[i].complete(const VisibleFollowingPage([], total: 0));
        await _drain();
      }
      expect(calls, 32);
      expect(peak, 2);
    },
  );

  test(
    'HTTP page budget is shared across authors and recovers next minute',
    () async {
      var calls = 0;
      filter = FollowedUploaderFilter(
        scope: scope,
        now: () => now,
        maxRequestsPerMinute: 3,
        fetch: (_, _, _) async {
          calls++;
          return VisibleFollowingPage(
            List.generate(50, (i) => i + 100),
            total: 1000,
          );
        },
      )..observe([1, 2, 3, 4]);
      await _drain();
      expect(calls, 3);
      expect([1, 2, 3, 4].any(filter.isHidden), false);
      now = now.add(const Duration(minutes: 1));
      filter.refresh();
      await _drain();
      expect(calls, 6);
    },
  );

  test(
    'timeout cancels transport but retains slots until transport finishes',
    () async {
      var calls = 0;
      final pending = <Completer<VisibleFollowingPage?>>[];
      final tokens = <CancelToken>[];
      filter = FollowedUploaderFilter(
        scope: scope,
        requestTimeout: const Duration(milliseconds: 5),
        fetch: (_, _, token) {
          calls++;
          tokens.add(token);
          final completer = Completer<VisibleFollowingPage?>();
          pending.add(completer);
          return completer.future;
        },
      )..observe([1, 2, 3]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(tokens.every((token) => token.isCancelled), true);
      expect(calls, 2);
      pending[0].complete(const VisibleFollowingPage([42], total: 1));
      pending[1].complete(null);
      await _drain();
      expect(calls, 3);
      pending[2].complete(null);
      await _drain();
      expect(filter.isHidden(1), false);
    },
  );

  test('cache eviction preserves the configured bound', () async {
    var calls = 0;
    filter = FollowedUploaderFilter(
      scope: scope,
      maxCacheEntries: 2,
      fetch: (_, _, _) async {
        calls++;
        return const VisibleFollowingPage([42], total: 1);
      },
    )..observe([1, 2, 3]);
    await _drain();
    expect(filter.isHidden(1), false);
    expect(filter.isHidden(2), true);
    expect(filter.isHidden(3), true);
    filter
      ..unobserve([1, 2, 3])
      ..observe([1]);
    await _drain();
    expect(calls, 4);
    expect(filter.isHidden(1), true);
  });
  test(
    'page preparation shares one deadline and keeps late results useful',
    () async {
      final called = <int>[];
      final pending = <Completer<VisibleFollowingPage?>>[];
      final tokens = <CancelToken>[];
      filter = FollowedUploaderFilter(
        scope: scope,
        fetch: (mid, _, token) {
          called.add(mid);
          tokens.add(token);
          final done = Completer<VisibleFollowingPage?>();
          pending.add(done);
          return done.future;
        },
      );
      await filter.prepare([1, 2], wait: const Duration(milliseconds: 5));
      expect(called, [1, 2]);
      expect(tokens.any((token) => token.isCancelled), false);
      expect(filter.isHidden(1), false);
      pending[0].complete(const VisibleFollowingPage([42], total: 1));
      pending[1].complete(const VisibleFollowingPage([], total: 0));
      await _drain();
      expect(filter.isHidden(1), true);
      expect(filter.hasCachedResult(2), true);
      await filter.prepare([1, 2]);
      expect(called, [1, 2], reason: 'Warm pages do not repeat network work.');
    },
  );

  test('changing scope releases preparation and rejects old results', () async {
    final delayed = Completer<VisibleFollowingPage?>();
    filter = FollowedUploaderFilter(
      scope: scope,
      fetch: (_, _, _) => delayed.future,
    );
    final version = filter.scopeVersion;
    final prepared = filter.prepare([1]);
    targets = {};
    filter.refresh();
    await prepared;
    expect(filter.scopeVersion, greaterThan(version));
    delayed.complete(const VisibleFollowingPage([42], total: 1));
    await _drain();
    expect(filter.isHidden(1), false);
  });
}
