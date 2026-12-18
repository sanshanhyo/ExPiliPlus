import 'dart:async';

import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/services/ai_comment_scanner.dart';
import 'package:fixnum/fixnum.dart';
import 'package:ex_piliplus/grpc/bilibili/pagination.pb.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/scheduler.dart';

ReplyInfo reply(int id, String text, [List<ReplyInfo> children = const []]) =>
    ReplyInfo(
      id: Int64(id),
      oid: Int64(10),
      type: Int64.ONE,
      content: Content(message: text),
      replies: children,
    );

void main() {
  const active = AiCommentScanOptions(
    enabled: true,
    threshold: 0.5,
    scanReplies: true,
    revision: 0,
  );

  testWidgets(
    'rapid subject changes skip queued pages after the active native batch',
    (tester) async {
      Future<int> simulate({required bool guarded}) async {
        var generation = 0;
        var batches = 0;
        var waitingBatches = -1;
        final scanner = AiCommentScanner(
          options: () => active,
          available: () => true,
          scores: (texts) async {
            if (texts.first == 'latest') waitingBatches = batches;
            batches++;
            await Future<void>.delayed(const Duration(milliseconds: 10));
            return List.filled(texts.length, .9);
          },
        );
        final obsolete = <MainListReply>[];
        final tasks = <Future<void>>[];
        for (var page = 0; page < 3; page++) {
          final epoch = ++generation;
          final data = MainListReply(
            replies: [for (var i = 0; i < 128; i++) reply(i + 1, 'p$page-$i')],
          );
          obsolete.add(data);
          tasks.add(
            scanner.filterMain(
              data,
              isCurrent: guarded ? () => generation == epoch : null,
            ),
          );
          await tester.pump();
        }
        expect(batches, 1);
        generation++;
        final latest = MainListReply(replies: [reply(999, 'latest')]);
        tasks.add(scanner.filterMain(latest));
        for (var i = 0; i < 16; i++) {
          await tester.pump(const Duration(milliseconds: 10));
          await tester.pump();
        }
        await Future.wait(tasks);
        expect(latest.replies, isEmpty);
        if (guarded) {
          expect(scanner.hiddenCount.value, 1);
          for (final page in obsolete) {
            expect(page.replies, hasLength(128));
          }
        }
        return waitingBatches;
      }

      // Identical synthetic latency and input. The reference queue completes
      // 3 × 4 obsolete batches before starting inference on the last video.
      expect(await simulate(guarded: false), 12);
      expect(await simulate(guarded: true), 1);
    },
  );

  test('stale nested scans preserve children and removed ancestry', () async {
    final entered = Completer<void>();
    final response = Completer<List<double>>();
    var current = true;
    final scanner = AiCommentScanner(
      options: () => active,
      available: () => true,
      scores: (_) {
        entered.complete();
        return response.future;
      },
    );
    final data = reply(1, 'root', [reply(2, 'child')]);
    final removed = <Int64, ReplyInfo>{};
    final work = scanner.filterDetail(
      data,
      isCurrent: () => current,
      removed: removed,
    );
    await entered.future;
    final queued = scanner.filterReplies(
      data.replies,
      nested: true,
      isCurrent: () => current,
      removed: removed,
    );
    current = false;
    response.complete([.9, .9]);
    expect(await work, isFalse);
    await queued;
    expect(data.replies, hasLength(1));
    expect(removed, isEmpty);
    expect(scanner.hiddenCount.value, 0);
  });

  test('only strictly higher scores hide roots and inline replies', () async {
    final scanner = AiCommentScanner(
      options: () => active,
      available: () => true,
      scores: (texts) async => texts.map(double.parse).toList(),
    );
    final response = MainListReply(
      upTop: reply(1, '0.8'),
      replies: [
        reply(2, '0.5', [reply(3, '0.9'), reply(4, '0.1')]),
      ],
    );
    await scanner.filterMain(response);
    expect(response.hasUpTop(), false);
    expect(response.replies.map((r) => r.id.toInt()), [2]);
    expect(response.replies.single.replies.map((r) => r.id.toInt()), [4]);
    expect(scanner.hiddenCount.value, 2);
  });

  test('reply scanning off preserves inline and expanded children', () async {
    final scanner = AiCommentScanner(
      options: () => const AiCommentScanOptions(
        enabled: true,
        threshold: 0.5,
        scanReplies: false,
        revision: 0,
      ),
      available: () => true,
      scores: (texts) async => texts.map(double.parse).toList(),
    );
    final response = MainListReply(
      replies: [
        reply(1, '0.1', [reply(2, '0.9')]),
      ],
    );
    await scanner.filterMain(response);
    expect(response.replies.single.replies, hasLength(1));
    final children = [reply(3, '0.9')];
    await scanner.filterReplies(children, nested: true);
    expect(children, hasLength(1));
    expect(scanner.hiddenCount.value, 0);
  });

  test('disabled or missing model never invokes native inference', () async {
    for (final enabled in [false, true]) {
      final scanner = AiCommentScanner(
        options: () => AiCommentScanOptions(
          enabled: enabled,
          threshold: 0.5,
          scanReplies: true,
          revision: 0,
        ),
        available: () => false,
        scores: (_) => throw StateError('must not run'),
      );
      final response = MainListReply(replies: [reply(1, '0.9')]);
      await scanner.filterMain(response);
      expect(response.replies, hasLength(1));
    }
  });

  test('malformed output and native failure retain the whole page', () async {
    for (final result in <Future<List<double>> Function(List<String>)>[
      (_) async => [],
      (_) async => [double.nan],
      (_) async => throw StateError('native failure'),
    ]) {
      final scanner = AiCommentScanner(
        options: () => active,
        available: () => true,
        scores: result,
      );
      final response = MainListReply(replies: [reply(1, '0.9')]);
      await scanner.filterMain(response);
      expect(response.replies, hasLength(1));
      expect(scanner.hiddenCount.value, 0);
    }
  });

  test(
    'a failed later batch leaves earlier positive scores unapplied',
    () async {
      var calls = 0;
      final scanner = AiCommentScanner(
        options: () => active,
        available: () => true,
        scores: (texts) async {
          if (++calls == 2) throw StateError('later native failure');
          return List.filled(texts.length, 0.9);
        },
      );
      final response = MainListReply(
        replies: [
          for (var i = 0; i < 33; i++) reply(i + 1, 'synthetic-$i'),
        ],
      );
      await scanner.filterMain(response);
      expect(response.replies, hasLength(33));
      expect(scanner.hiddenCount.value, 0);
    },
  );

  test(
    'changing settings during inference discards an obsolete result',
    () async {
      var options = active;
      final pending = Completer<List<double>>();
      final entered = Completer<void>();
      final scanner = AiCommentScanner(
        options: () => options,
        available: () => true,
        scores: (_) {
          entered.complete();
          return pending.future;
        },
      );
      final response = MainListReply(replies: [reply(1, '0.9')]);
      final task = scanner.filterMain(response);
      await entered.future;
      options = const AiCommentScanOptions(
        enabled: false,
        threshold: 0.5,
        scanReplies: true,
        revision: 1,
      );
      pending.complete([0.9]);
      await task;
      expect(response.replies, hasLength(1));
      expect(scanner.hiddenCount.value, 0);
    },
  );

  test(
    'batches, caches duplicate text, and de-duplicates count on reload',
    () async {
      final sizes = <int>[];
      final persisted = <int>[];
      final scanner = AiCommentScanner(
        options: () => active,
        available: () => true,
        scores: (texts) async {
          sizes.add(texts.length);
          return List.filled(texts.length, 0.9);
        },
        persistCount: (count) async {
          persisted.add(count);
        },
      );
      MainListReply page() => MainListReply(
        replies: [
          for (var i = 0; i < 70; i++) reply(i + 1, 'text-$i'),
          reply(71, 'text-0'),
        ],
      );
      final first = page();
      await scanner.filterMain(first);
      expect(first.replies, isEmpty);
      expect(sizes, [32, 32, 6]);
      expect(scanner.hiddenCount.value, 71);
      await scanner.filterMain(page());
      await Future<void>.delayed(Duration.zero);
      expect(sizes, [32, 32, 6]);
      expect(scanner.hiddenCount.value, 71);
      expect(persisted, [71]);
    },
  );

  test('detail removals preserve blocked parent data for reply tree', () async {
    final scanner = AiCommentScanner(
      options: () => active,
      available: () => true,
      scores: (texts) async => texts.map(double.parse).toList(),
    );
    final data = [reply(1, '0.9'), reply(2, '0.1')];
    final removed = <Int64, ReplyInfo>{};
    await scanner.filterReplies(data, nested: true, removed: removed);
    expect(data.single.id, Int64(2));
    expect(removed[Int64.ONE]?.content.message, '0.9');
  });

  test(
    'a directly loaded root is hidden even with child scanning off',
    () async {
      final scanner = AiCommentScanner(
        options: () => const AiCommentScanOptions(
          enabled: true,
          threshold: 0.5,
          scanReplies: false,
          revision: 0,
        ),
        available: () => true,
        scores: (texts) async => texts.map(double.parse).toList(),
      );
      final root = reply(1, '0.9', [reply(2, '0.9')]);
      expect(await scanner.filterDetail(root), true);
      expect(root.id, Int64.ONE);
      expect(root.replies, hasLength(1));
      expect(scanner.hiddenCount.value, 1);
    },
  );

  test(
    'direct detail scan preserves low children and removed ancestry',
    () async {
      final scanner = AiCommentScanner(
        options: () => active,
        available: () => true,
        scores: (texts) async => texts.map(double.parse).toList(),
      );
      final root = reply(1, '0.9', [reply(2, '0.9'), reply(3, '0.1')]);
      final removed = <Int64, ReplyInfo>{};
      expect(await scanner.filterDetail(root, removed: removed), true);
      expect(root.replies.single.id, Int64(3));
      expect(removed[Int64(2)]?.content.message, '0.9');
      expect(scanner.hiddenCount.value, 2);
    },
  );

  test(
    'empty AI page preserves pagination without requesting another page',
    () async {
      final scanner = AiCommentScanner(
        options: () => active,
        available: () => true,
        scores: (texts) async => List.filled(texts.length, 0.9),
      );
      final response = MainListReply(
        replies: [reply(1, 'text')],
        paginationReply: FeedPaginationReply(nextOffset: 'original-next'),
        cursor: CursorReply(isEnd: false),
      );
      await scanner.filterMain(response);
      expect(response.replies, isEmpty);
      expect(response.paginationReply.nextOffset, 'original-next');
      expect(response.cursor.isEnd, false);
    },
  );

  testWidgets('frames keep ticking while native batches are pending', (
    tester,
  ) async {
    var ticks = 0;
    final ticker = Ticker((_) => ticks++);
    final pending = <({Completer<List<double>> result, int count})>[];
    final scanner = AiCommentScanner(
      options: () => active,
      available: () => true,
      scores: (texts) {
        final result = Completer<List<double>>();
        pending.add((result: result, count: texts.length));
        return result.future;
      },
    );
    ticker.start();
    final response = MainListReply(
      replies: [
        for (var i = 0; i < 100; i++) reply(i + 1, 'synthetic-$i'),
      ],
    );
    final task = scanner.filterMain(response);
    try {
      await tester.pump();
      for (var batch = 0; batch < 4; batch++) {
        expect(pending, hasLength(1));
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 16));
        final request = pending.removeAt(0);
        request.result.complete(List.filled(request.count, 0.1));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await task;
      expect(ticks, greaterThanOrEqualTo(8));
      expect(response.replies, hasLength(100));
    } finally {
      ticker.dispose();
    }
  });
}
