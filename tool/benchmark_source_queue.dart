// Run with dart tool/benchmark_source_queue.dart. No Flutter engine, disk I/O
// or network involved. Measure only accepted source transitions, then release.
// A burst of simultaneous replacements would skip all but the final request.
import 'package:yuri/plugin/pl_player/utils/native_source_queue.dart';

Future<void> main() async {
  final samples = <int>[];
  for (var iteration = 0; iteration < 40; iteration++) {
    final elapsed = await measureTransitions();
    if (iteration >= 9) samples.add(elapsed);
  }
  samples.sort();
  // ignore: avoid_print
  print(
    'P5 source transitions median ${samples[15]} us/2000, samples $samples',
  );
}

Future<int> measureTransitions() async {
  final clock = Stopwatch()..start();
  final queue = NativeSourceQueue();
  var completed = 0;
  Future<void> open() async {
    completed++;
  }

  Future<void> stop() async {}
  bool active() => true;
  for (var i = 0; i < 2000; i++) {
    await queue.replace(
      (load) => load.open(openPaused: open, stop: stop),
      isCurrent: active,
    );
  }
  await queue.close(stop);
  clock.stop();
  if (completed != 2000 || queue.processing) {
    throw StateError('Queue did not drain');
  }
  return clock.elapsedMicroseconds;
}
