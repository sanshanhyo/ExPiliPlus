import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/features/recommendations/desktop_recommendation_session.dart';
import 'package:yuri/features/recommendations/mobile_recommendation_session.dart';

void main() {
  test(
    'mobile account reset drains lookup and rejects stale retained rows',
    () async {
      final session = MobileRecommendationSession<int>();
      final pending = Completer<List<int>>();
      final started = Completer<void>();
      final old = session.load(
        refresh: true,
        filterEnabled: true,
        stillCurrent: () => true,
        fetch: (page) async => const [1],
        previous: () => const [2],
        filter: (items) async {
          if (items.first == 1) return items;
          started.complete();
          return pending.future;
        },
        publish: (items, boundary) => fail('old account rows published'),
        onError: (e) => fail(e.toString()),
      );
      await started.future;
      final accountChange = session.reset();
      final settingsChange = session.reset();
      pending.complete([2]);
      await old;
      expect(await accountChange, isFalse);
      expect(await settingsChange, isTrue);
      expect(session.nextPage, 0);
      expect(session.isLoading, isFalse);
    },
  );

  test('desktop fills two screens then prefetches one only near end', () async {
    final session = DesktopRecommendationSession<int>(
      fetchPage: (page) async => List.generate(12, (i) => page * 12 + i),
      itemKey: (i) => i.toString(),
      onChanged: () {},
      requestSpacing: Duration.zero,
    );
    await session.configureViewport(
      columns: 4,
      viewportHeight: 600,
      itemExtent: 200,
    );
    await session.refresh(keepHistory: true);
    expect(session.items, hasLength(24));
    await session.ensureBuffer(nearEnd: false);
    expect(session.items, hasLength(24));
    await session.ensureBuffer(nearEnd: true);
    expect(session.items, hasLength(36));
    await session.configureViewport(
      columns: 1,
      viewportHeight: double.nan,
      itemExtent: 0,
    );
    expect(session.minimumItemCount, 24);
    expect(session.historyLength, 1);
  });
}
