import 'dart:ui' show Size;

import 'package:ex_piliplus/pages/dynamics/widgets/author_wheel_motion.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<WheelPulse> events;
  var time = 0;
  AuthorWheelMotion motion({
    bool left = true,
    double y = 480,
    int count = 100,
    int start = 30,
  }) => AuthorWheelMotion(
    initialIndex: start,
    count: count,
    fromLeft: left,
    origin: Offset(left ? 0 : 400, y),
    size: const Size(400, 800),
    elapsedMs: () => time,
    pulse: events.add,
  );
  setUp(() {
    events = [];
    time = 0;
  });
  test('ordinary scroll does not buzz', () {
    expect((motion()..move(const Offset(6, 380))).finish(), isNull);
    expect(events, isEmpty);
  });
  for (final left in [true, false]) {
    test('mirror $left: precision, hold, gear hysteresis and braking', () {
      Offset at(double dx, double y) => Offset(left ? dx : 400 - dx, y);
      final m = motion(left: left)
        ..move(at(34, 480))
        ..move(at(34, 472));
      expect(m.index, 30);
      m.move(at(40, 440));
      expect(m.index, 31);
      expect(m.speed, 0);
      m.move(at(40, 300));
      expect(m.speed, 8);
      m.move(at(130, 300));
      expect(m.speed, 28);
      expect(m.position, 32);
      m.move(at(110, 300));
      expect(m.fast, isTrue);
      for (var i = 0; i < 100; i++) {
        time += 10;
        m.advance(const Duration(milliseconds: 10));
      }
      expect(m.index, 60);
      expect(events.where((e) => e == WheelPulse.tick).length, lessThan(15));
      m.move(at(90, 480));
      expect(m.speed, 0);
      expect(m.fast, isFalse);
      expect(m.finish(), 60);
      expect(m.finish(), isNull);
      expect(events.last, WheelPulse.confirm);
    });
  }
  test('cancel at center freezes selection with no catch-up', () {
    final m = motion()
      ..move(const Offset(42, 480))
      ..move(const Offset(42, 125));
    expect(m.cancelling, isFalse);
    final saved = m.position;
    m
      ..move(const Offset(185, 500))
      ..move(const Offset(175, 700));
    expect(m.cancelling, isTrue);
    m.move(const Offset(150, 700));
    expect(m.cancelling, isFalse);
    expect(m.position, saved);
    m.move(const Offset(190, 700));
    expect(m.finish(), isNull);
  });
  test(
    'both seams are ordinary ticks and the raw position stays continuous',
    () {
      final m = motion(count: 3, start: 0)..move(const Offset(42, 520));
      expect(m.slot, -1);
      expect(m.index, 2);
      time += 60;
      m.move(const Offset(42, 440));
      expect(m.slot, 0);
      expect(m.index, 0);
      expect(events, [WheelPulse.open, WheelPulse.tick, WheelPulse.tick]);
    },
  );
  for (final sign in [-1, 1]) {
    test('wraps for multiple turns and preserves focus on append $sign', () {
      final m = motion(count: 3, start: 0)
        ..move(Offset(145, 480 - sign * 190.0))
        ..advance(const Duration(seconds: 1));
      expect(m.position.abs(), lessThan(3));
      for (var i = 0; i < 50; i++) {
        m.advance(const Duration(milliseconds: 16));
      }
      expect(m.slot.abs(), greaterThan(20));
      final focus = m.index;
      final fraction = m.position - m.slot;
      m.count = 15;
      expect(m.index, focus);
      expect(m.position - m.slot, closeTo(fraction, 1e-10));
      expect(m.advance(const Duration(milliseconds: 16)), isTrue);
      expect(m.finish(), inInclusiveRange(0, 14));
    });
  }
  test('singleton does not tick, adding a page enables movement', () {
    final m = motion(count: 1)..move(const Offset(140, 180));
    expect(m.advance(const Duration(milliseconds: 20)), isFalse);
    expect(events, [WheelPulse.open]);
    m.count = 2;
    expect(m.advance(const Duration(milliseconds: 20)), isTrue);
    expect(m.index, 1);
  });
  test('short downward travel near bottom can reach full reverse', () {
    final m = motion(y: 720)..move(const Offset(50, 795));
    expect(m.speed, -8);
    expect(m.index, 28);
    m.move(const Offset(50, 720));
    expect(m.finish(), 28);
  });
}
