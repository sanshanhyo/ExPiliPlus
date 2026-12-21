import 'dart:async';
import 'dart:typed_data';

import 'package:ex_piliplus/models/common/live_preview_mode.dart';
import 'package:ex_piliplus/pages/live/desktop_live_preview.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox<dynamic>(
      'setting',
      bytes: Uint8List(0),
    );
  });
  tearDownAll(Hive.close);

  test(
    'a slow create, 100 replacements and stale releases never overlap',
    () async {
      final pool = LivePreviewPool();
      var count = 0;
      var starts = 0;
      var peak = 0;
      final gate = Completer<void>();
      final firstStarted = Completer<void>();
      Future<Future<void> Function()> start() async {
        starts++;
        count++;
        if (count > peak) peak = count;
        if (!firstStarted.isCompleted) firstStarted.complete();
        await gate.future;
        return () async {
          await Future<void>.delayed(Duration.zero);
          count--;
        };
      }

      final first = pool.acquire(0, start);
      await firstStarted.future;
      final pending = <Future<void>>[first];
      for (var i = 1; i <= 100; i++) {
        pending
          ..add(pool.acquire(i, start))
          ..add(pool.release(i - 1));
      }
      gate.complete();
      await Future.wait(pending);
      expect(peak, 1);
      expect(starts, 2);
      expect(count, 1);
      await pool.release(100);
      expect(count, 0);
    },
  );

  testWidgets('hung network open allows replacement and times out safely', (
    tester,
  ) async {
    final pool = LivePreviewPool();
    final gate = Completer<void>();
    var disposed = 0;
    Future<Future<void> Function()> allocate() => Future.value(() {
      disposed++;
      return Future<void>.value();
    });
    await pool.acquire(1, allocate);
    final first = pool.open(1, () => gate.future);
    await pool.acquire(2, allocate);
    expect(disposed, 1);
    expect(pool.owns(2), isTrue);
    final second = pool.open(2, () => gate.future);
    await tester.pump(const Duration(seconds: 11));
    expect(await first, isFalse);
    expect(await second, isFalse);
    expect(disposed, 2);
    await pool.acquire(3, allocate);
    gate.complete();
    await tester.pump();
    expect(pool.owns(3), isTrue);
    await pool.release(3);
    expect(disposed, 3);
  });

  test('failed player creation does not poison the queue', () async {
    final pool = LivePreviewPool();
    await expectLater(
      pool.acquire(1, () async => throw StateError('unavailable')),
      throwsStateError,
    );
    var stopped = false;
    await pool.acquire(
      2,
      () async => () {
        stopped = true;
        return Future<void>.value();
      },
    );
    await pool.release(2);
    expect(stopped, isTrue);
  });

  testWidgets(
    'hover delay, room changes, disabled and automatic modes, background',
    (tester) async {
      final calls = <int>[];
      const key = SettingBoxKey.desktopLivePreview;
      final stale = Completer<String?>();
      Future<void> show(int room, {bool hover = true, bool visible = true}) =>
          tester.pumpWidget(
            DesktopLivePreview(
              roomId: room,
              hovered: hover,
              visible: visible,
              muted: true,
              onPlaying: (_) => fail('no frames expected'),
              resolve: (room) {
                calls.add(room);
                if (room == 1) return stale.future;
                return Future.error(TimeoutException('offline'));
              },
            ),
          );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await show(1);
      await tester.pump(const Duration(milliseconds: 799));
      expect(calls, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(calls, [1]);
      for (var i = 2; i <= 51; i++) {
        await show(i);
        await tester.pump(const Duration(milliseconds: 30));
      }
      stale.complete('stale');
      await tester.pump(const Duration(seconds: 1));
      expect(calls, [1, 51]);
      await GStorage.setting.put(key, LivePreviewMode.off.index);
      await show(52);
      await tester.pump(const Duration(seconds: 1));
      expect(calls, [1, 51]);
      await show(53, hover: false);
      await GStorage.setting.put(key, LivePreviewMode.automatic.index);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(calls, [1, 51, 53]);
      await show(54, visible: false);
      await tester.pump(const Duration(seconds: 1));
      await show(55);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump(const Duration(seconds: 1));
      expect(calls, [1, 51, 53]);
      await tester.pumpWidget(const SizedBox());
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(tester.takeException(), isNull);
    },
  );
}
