import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/painting.dart' show Offset, Size, EdgeInsets;

import 'package:ex_piliplus/utils/storage_pref.dart' show Pref;
import 'package:flutter/services.dart' show HapticFeedback;

enum WheelPulse { open, tick, cancel, confirm }

void defaultWheelPulse(WheelPulse event) {
  if (!Pref.authorWheelHaptics) return;
  unawaited(switch (event) {
    WheelPulse.tick => HapticFeedback.selectionClick(),
    _ => HapticFeedback.lightImpact(),
  });
}

/// A single edge drag. Vertical deltas are integrated, never rescaled when
/// the thumb changes gears or re-enters from the cancellation zone.
class AuthorWheelMotion {
  AuthorWheelMotion({
    required int initialIndex,
    required int count,
    required this.fromLeft,
    required this.origin,
    required this.size,
    this.padding = EdgeInsets.zero,
    this.pulse = defaultWheelPulse,
    int Function()? elapsedMs,
  }) : assert(count > 0),
       _count = count,
       position = initialIndex.clamp(0, count - 1).toDouble(),

       _elapsedMs = elapsedMs ?? _clock();

  static int Function() _clock() {
    final watch = Stopwatch()..start();
    return () => watch.elapsedMilliseconds;
  }

  int _count;
  int get count => _count;
  set count(int value) {
    if (value <= 0 || value == _count) return;
    // Rebase whole turns only. Preserve both the focused author and the
    // fraction between adjacent slots while new pages are appended.
    final turns = (slot - index) ~/ _count;
    position += turns * (value - _count);
    _count = value;
  }

  final bool fromLeft;
  final Offset origin;
  final Size size;
  final EdgeInsets padding;
  double get cancelX => size.width / 2 + (fromLeft ? -20 : 20);
  double speed = 0;
  int _lastStep = 0;
  final void Function(WheelPulse) pulse;
  final int Function() _elapsedMs;

  int _lastTick = -100;
  bool _done = false;
  double position;
  int get slot => (position + .5).floor();
  int indexForSlot(int value) => value % count;
  int get index => indexForSlot(slot);
  bool active = false;
  bool cancelling = false;
  bool fast = false;
  double progress = 0;

  void move(Offset at) {
    if (_done) return;
    final inward = (at.dx - origin.dx) * (fromLeft ? 1 : -1);
    if (!active) {
      progress = (inward / 32).clamp(0.0, 1.0);
      if (progress < 1) return;
      active = true;
      pulse(WheelPulse.open);
    }
    final remaining = (cancelX - at.dx) * (fromLeft ? 1 : -1);
    final gear = ((cancelX - origin.dx).abs() * .64).clamp(64.0, 124.0);
    fast = inward >= gear - (fast ? 14 : 0);
    final dy = origin.dy - at.dy;
    // Keep both directions usable even when the thumb starts near the
    // home indicator. The pivot stays fixed for the lifetime of this drag.
    final room = dy >= 0
        ? origin.dy - padding.top
        : size.height - padding.bottom - origin.dy;
    final extent = (room - 8).clamp(32.0, 156.0);
    final distance = dy.abs() / extent;
    final direction = dy.sign.toInt();
    final step =
        direction *
        (distance >= .36
            ? 2
            : distance >= .16
            ? 1
            : 0);
    if (remaining <= (cancelling ? 14 : 0)) {
      if (!cancelling) pulse(WheelPulse.cancel);
      cancelling = true;
      speed = 0;
      return;
    }
    if (cancelling) {
      cancelling = false;
      _lastStep = step;
      return;
    }
    // Only outward travel selects items. Returning to neutral brakes the
    // wheel instead of undoing all the ticks accumulated during a hold.
    if (step != 0 &&
        (_lastStep == 0 ||
            step.sign != _lastStep.sign ||
            step.abs() > _lastStep.abs())) {
      final delta = step.sign == _lastStep.sign ? step - _lastStep : step;
      _apply(slot.toDouble() + delta);
    }
    // A little hysteresis keeps tiny thumb jitters from adding extra steps.
    if (step.abs() >= _lastStep.abs() ||
        step.sign != _lastStep.sign && step != 0 ||
        distance < (_lastStep.abs() == 2 ? .30 : .10)) {
      _lastStep = step;
    }
    final t = ((distance - .43) / .57).clamp(0.0, 1.0);
    speed = t == 0 ? 0 : direction * (2 + (fast ? 26 : 6) * t * t);
  }

  bool advance(Duration dt) {
    if (_done || !active || cancelling || speed == 0 || dt <= Duration.zero) {
      return false;
    }
    final old = position;
    // Drop stalled time rather than leaping past selectable authors.
    final seconds = math.min(dt.inMicroseconds, 33000) / 1e6;
    _apply(position + speed * seconds);
    return position != old;
  }

  void _apply(double raw) {
    final previous = index;
    if (count <= 1) return;
    position = raw;
    if (index != previous) {
      final now = _elapsedMs();
      if (now - _lastTick >= (speed.abs() > 12 ? 82 : 42)) {
        _lastTick = now;
        pulse(WheelPulse.tick);
      }
    }
  }

  int? finish({bool cancelled = false}) {
    if (_done) return null;
    _done = true;
    speed = 0;
    if (!active || cancelling || cancelled) return null;
    pulse(WheelPulse.confirm);
    return index;
  }

  void dispose() {
    _done = true;
    speed = 0;
  }
}
