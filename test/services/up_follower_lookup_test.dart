import 'dart:async';

import 'package:ex_piliplus/services/up_follower_lookup.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'deduplicates valid UIDs and preserves a known zero follower count',
    () async {
      final calls = <int>[];
      final lookup = UpFollowerLookup(
        fetch: (mid, _) async {
          calls.add(mid);
          return switch (mid) {
            1 => 0,
            2 => 1500,
            3 => null,
            4 => '100',
            5 => -1,
            _ => 5.5,
          };
        },
      );

      expect(
        await lookup.getFollowerCounts([1, 1, 0, -1, 2, 3, 4, 5, 6]),
        {1: 0, 2: 1500},
      );
      expect(calls, [1, 2, 3, 4, 5, 6]);
    },
  );

  test('overlapping calls share the same pending uploader', () async {
    final pending = Completer<Object?>();
    var calls = 0;
    final lookup = UpFollowerLookup(
      fetch: (_, _) {
        calls++;
        return pending.future;
      },
    );

    final first = lookup.getFollowerCounts([10, 10]);
    final second = lookup.getFollowerCounts([10]);
    expect(calls, 1);
    pending.complete(2000);

    expect(await first, {10: 2000});
    expect(await second, {10: 2000});
    expect(await lookup.getFollowerCounts([10]), {10: 2000});
    expect(calls, 1);
  });

  test('bounds active requests across callers and starts queued work after completion', () async {
    final pending = <int, Completer<Object?>>{};
    var active = 0;
    var peak = 0;
    final lookup = UpFollowerLookup(
      maxConcurrentRequests: 2,
      fetch: (mid, _) async {
        active++;
        if (active > peak) peak = active;
        final request = pending[mid] = Completer<Object?>();
        try {
          return await request.future;
        } finally {
          active--;
        }
      },
    );

    final first = lookup.getFollowerCounts([1, 2]);
    final second = lookup.getFollowerCounts([2, 3]);
    expect(pending.keys, [1, 2]);
    pending[1]!.complete(100);
    await Future<void>.delayed(Duration.zero);
    expect(pending.keys, [1, 2, 3]);
    pending[2]!.complete(200);
    pending[3]!.complete(300);

    expect(await first, {1: 100, 2: 200});
    expect(await second, {2: 200, 3: 300});
    expect(peak, 2);
  });

  test(
    'a page deadline returns partial counts and discards unstarted work',
    () async {
      final pending = Completer<Object?>();
      final calls = <int>[];
      CancelToken? slowToken;
      final lookup = UpFollowerLookup(
        maxConcurrentRequests: 1,
        batchTimeout: const Duration(milliseconds: 25),
        fetch: (mid, token) {
          calls.add(mid);
          if (mid == 1) return Future.value(0);
          slowToken = token;
          return pending.future;
        },
      );

      expect(await lookup.getFollowerCounts([1, 2, 3]), {1: 0});
      expect(calls, [1, 2]);
      expect(slowToken!.isCancelled, isTrue);
      pending.complete(999);
      await Future<void>.delayed(Duration.zero);
      // The late result belongs to cancelled work and cannot overwrite failure.
      expect(
        await lookup.getFollowerCounts([2], timeout: Duration.zero),
        isEmpty,
      );
    },
  );

  test(
    'cancelled transports keep their slots until they actually exit',
    () async {
      final pending = <int, Completer<Object?>>{};
      final tokens = <CancelToken>[];
      final lookup = UpFollowerLookup(
        maxConcurrentRequests: 2,
        batchTimeout: const Duration(milliseconds: 20),
        requestTimeout: const Duration(milliseconds: 10),
        fetch: (mid, token) {
          tokens.add(token);
          return (pending[mid] = Completer<Object?>()).future;
        },
      );

      expect(await lookup.getFollowerCounts([1, 2]), isEmpty);
      expect(tokens.every((token) => token.isCancelled), isTrue);
      expect(await lookup.getFollowerCounts([3, 4]), isEmpty);
      expect(pending.keys, [1, 2]);
      pending[1]!.complete(100);
      pending[2]!.complete(200);
      await Future<void>.delayed(Duration.zero);

      final resumed = lookup.getFollowerCounts([5]);
      expect(pending.keys, [1, 2, 5]);
      pending[5]!.complete(500);
      expect(await resumed, {5: 500});
    },
  );

  test(
    'a cancelled caller does not cancel another caller sharing its UID',
    () async {
      final pending = Completer<Object?>();
      CancelToken? token;
      final lookup = UpFollowerLookup(
        fetch: (_, value) {
          token = value;
          return pending.future;
        },
      );

      final impatient = lookup.getFollowerCounts(
        [1],
        timeout: const Duration(milliseconds: 10),
      );
      final patient = lookup.getFollowerCounts([1]);
      expect(await impatient, isEmpty);
      expect(token!.isCancelled, isFalse);
      pending.complete(700);
      expect(await patient, {1: 700});
    },
  );

  test(
    'bounded pending work cannot grow into a request for every input UID',
    () async {
      final calls = <int>[];
      final lookup = UpFollowerLookup(
        maxConcurrentRequests: 1,
        maxPendingRequests: 2,
        fetch: (mid, _) async {
          calls.add(mid);
          return mid * 100;
        },
      );

      expect(
        await lookup.getFollowerCounts(List.generate(1000, (i) => i + 1)),
        {
          1: 100,
          2: 200,
        },
      );
      expect(calls, [1, 2]);
    },
  );

  test('positive and failure cache entries expire without converting failure to zero', () async {
    var now = DateTime.utc(2026, 12, 1);
    final calls = <int>[];
    final lookup = UpFollowerLookup(
      now: () => now,
      fetch: (mid, _) async {
        calls.add(mid);
        if (mid == 2) throw StateError('statistics unavailable');
        return 0;
      },
    );

    expect(await lookup.getFollowerCounts([1, 2]), {1: 0});
    expect(await lookup.getFollowerCounts([1, 2]), {1: 0});
    expect(calls, [1, 2]);
    now = now.add(const Duration(seconds: 30));
    expect(await lookup.getFollowerCounts([1, 2]), {1: 0});
    expect(calls, [1, 2, 2]);
    now = now.add(const Duration(minutes: 30));
    expect(await lookup.getFollowerCounts([1]), {1: 0});
    expect(calls, [1, 2, 2, 1]);
  });

  test(
    'uses a bounded recent cache and a zero-budget call never requests data',
    () async {
      final calls = <int>[];
      final lookup = UpFollowerLookup(
        maxCacheEntries: 2,
        fetch: (mid, _) async {
          calls.add(mid);
          return mid * 10;
        },
      );

      expect(
        await lookup.getFollowerCounts([1, 2, 3], timeout: Duration.zero),
        isEmpty,
      );
      expect(calls, isEmpty);
      expect(await lookup.getFollowerCounts([1, 2]), {1: 10, 2: 20});
      expect(await lookup.getFollowerCounts([1], timeout: Duration.zero), {
        1: 10,
      });
      expect(await lookup.getFollowerCounts([3]), {3: 30});
      expect(
        await lookup.getFollowerCounts([1, 2, 3], timeout: Duration.zero),
        {
          1: 10,
          3: 30,
        },
      );
      expect(calls, [1, 2, 3]);
    },
  );
}
