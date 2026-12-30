import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/plugin/pl_player/utils/playback_rate_queue.dart';

void main() {
  late PlaybackRateQueue queue;
  late Completer<void> gate;
  late List<double> writes;
  late List<double> published;
  late double native;

  setUp(() {
    queue = PlaybackRateQueue();
    gate = Completer<void>();
    writes = [];
    published = [];
    native = 1.25;
  });

  Future<void> apply(double speed) => queue.apply(
    speed,
    current: () => native,
    write: (value) async {
      writes.add(value);
      await gate.future;
      native = value;
    },
    publish: published.add,
  );

  test('release before native dispatch skips both writes', () async {
    await Future.wait([apply(2.5), apply(1.25)]);
    expect(writes, isEmpty);
    expect(published, [1.25]);
  });

  test('release during the native write restores the selected rate', () async {
    final start = apply(2.5);
    await Future<void>.delayed(Duration.zero);
    expect(writes, [2.5]);
    final release = apply(1.25);
    gate.complete();
    await Future.wait([start, release]);
    expect(writes, [2.5, 1.25]);
    expect(published, [1.25]);
  });

  test('repeated holds coalesce pending native changes', () async {
    final start = apply(2.5);
    await Future<void>.delayed(Duration.zero);
    final release = apply(1.25);
    final again = apply(2.5);
    gate.complete();
    await Future.wait([start, release, again]);
    expect(writes, [2.5]);
    expect(published, [2.5]);
  });

  test('retired playback cannot publish or start a pending write', () async {
    final start = apply(2.5);
    await Future<void>.delayed(Duration.zero);
    final release = apply(1.25);
    queue.invalidate();
    gate.complete();
    await Future.wait([start, release]);
    expect(writes, [2.5]);
    expect(published, isEmpty);
  });
}
