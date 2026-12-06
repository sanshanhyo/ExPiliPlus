import 'dart:async';

import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/services/smart_skip/fallback.dart';
import 'package:flutter_test/flutter_test.dart';

SegmentItemModel _community({
  String uuid = 'community',
  String category = 'sponsor',
  String action = 'skip',
  int start = 10000,
  int end = 20000,
}) => SegmentItemModel(
  cid: '123',
  category: category,
  actionType: action,
  segment: [start, end],
  uuid: uuid,
);

SegmentItemModel _local({
  int start = 30000,
  int end = 40000,
  bool autoEligible = false,
}) => SegmentItemModel.fromSmartSkip(
  cid: 123,
  durationMs: 100000,
  startMs: start,
  endMs: end,
  autoEligible: autoEligible,
);

void main() {
  test(
    'disabled local fallback preserves community markers without detection',
    () async {
      var calls = 0;
      final marker = _community(category: 'intro');
      final result = await SmartSkipFallback.resolve(
        mirror: Success([marker]),
        localEnabled: () => false,
        detectLocal: () async {
          calls++;
          return [_local()];
        },
      );
      expect(result, [marker]);
      expect(calls, 0);
    },
  );

  test(
    'local fallback disabled during analysis cannot publish its result',
    () async {
      var enabled = true;
      final pending = Completer<List<SegmentItemModel>>();
      final result = SmartSkipFallback.resolve(
        mirror: const Success([]),
        localEnabled: () => enabled,
        detectLocal: () => pending.future,
      );
      enabled = false;
      pending.complete([_local()]);
      expect(await result, isEmpty);
    },
  );
  test('a community sponsor result avoids all local detection work', () async {
    var localCalls = 0;
    final community = [_community()];
    final result = await SmartSkipFallback.resolve(
      mirror: Success(community),
      detectLocal: () async {
        localCalls++;
        return [_local()];
      },
    );
    expect(localCalls, 0);
    expect(result, same(community));
  });

  test(
    'full-video or mute sponsor annotations also avoid redundant local ads',
    () async {
      for (final item in [
        _community(action: 'full', start: 0, end: 0),
        _community(action: 'mute'),
      ]) {
        var localCalls = 0;
        final result = await SmartSkipFallback.resolve(
          mirror: Success([item]),
          detectLocal: () async {
            localCalls++;
            return [_local()];
          },
        );
        expect(localCalls, 0, reason: item.actionType);
        expect(result.single, same(item));
      }
    },
  );

  test('empty responses and unavailable mirrors both fall back once', () async {
    for (final state in <LoadingState<List<SegmentItemModel>>>[
      const Success([]),
      const Error('unavailable', code: 503),
      const Error('timed out'),
    ]) {
      var localCalls = 0;
      final local = _local();
      final result = await SmartSkipFallback.resolve(
        mirror: state,
        detectLocal: () async {
          localCalls++;
          return [local];
        },
      );
      expect(localCalls, 1);
      expect(result.single, same(local));
      expect(result.single.autoEligible, isFalse);
      expect(result.single.isCurrentSmartSkip, isTrue);
    }
  });

  test('a highlight survives alongside the inferred sponsor range', () async {
    final highlight = _community(
      uuid: 'highlight',
      category: 'poi_highlight',
      action: 'poi',
      start: 35000,
      end: 35000,
    );
    final local = _local();
    final result = await SmartSkipFallback.resolve(
      mirror: Success([highlight]),
      detectLocal: () async => [local],
    );
    expect(result, [local, highlight]);
    expect(highlight.segment, [35000, 35000]);
    expect(highlight.actionType, 'poi');
  });

  test(
    'unrelated community categories are retained when there is no sponsor',
    () async {
      final intro = _community(category: 'intro');
      final local = _local();
      final result = await SmartSkipFallback.resolve(
        mirror: Success([intro]),
        detectLocal: () async => [local],
      );
      expect(result, [intro, local]);
    },
  );

  test(
    'overlapping inferred ranges cannot replace existing community intervals',
    () async {
      final intro = _community(category: 'intro');
      final overlapping = _local(start: 15000, end: 25000);
      final adjacent = _local(start: 20000, end: 25000);
      final result = await SmartSkipFallback.resolve(
        mirror: Success([intro]),
        detectLocal: () async => [overlapping, adjacent],
      );
      expect(result, [intro, adjacent]);
    },
  );

  test(
    'failed local detection preserves the remaining community data',
    () async {
      final highlight = _community(
        category: 'poi_highlight',
        action: 'poi',
        start: 5000,
        end: 5000,
      );
      final result = await SmartSkipFallback.resolve(
        mirror: Success([highlight]),
        detectLocal: () => Future.error(StateError('subtitle unavailable')),
      );
      expect(result, [highlight]);
    },
  );

  test('an already stale part never starts local detection or publishes mirror data', () async {
    var localCalls = 0;
    final result = await SmartSkipFallback.resolve(
      mirror: Success([_community()]),
      detectLocal: () async {
        localCalls++;
        return [_local()];
      },
      cancelled: () => true,
    );
    expect(result, isEmpty);
    expect(localCalls, 0);
  });

  test(
    'switching parts while local detection runs discards the complete result',
    () async {
      var cancelled = false;
      final pending = Completer<List<SegmentItemModel>>();
      final result = SmartSkipFallback.resolve(
        mirror: Success([_community(category: 'intro')]),
        detectLocal: () => pending.future,
        cancelled: () => cancelled,
      );
      cancelled = true;
      pending.complete([_local(autoEligible: true)]);
      expect(await result, isEmpty);
    },
  );

  test(
    'switching parts while local detection fails also discards community data',
    () async {
      var cancelled = false;
      final pending = Completer<List<SegmentItemModel>>();
      final result = SmartSkipFallback.resolve(
        mirror: Success([_community(category: 'intro')]),
        detectLocal: () => pending.future,
        cancelled: () => cancelled,
      );
      cancelled = true;
      pending.completeError(StateError('stale request'));
      expect(await result, isEmpty);
    },
  );
}
