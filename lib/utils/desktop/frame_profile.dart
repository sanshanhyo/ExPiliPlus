import 'dart:convert';
import 'dart:io';

import 'package:flutter/scheduler.dart';

/// Opt-in desktop Profile measurement. Only timings are sent to stdout.
/// Raster duration includes raster-thread work, not isolated GPU execution.
void startDesktopFrameProfile() {
  if (Platform.environment['EX_PILI_FRAME_PROFILE'] != '1') return;
  final scheduler = SchedulerBinding.instance;
  var remaining = 36000;
  void report(List<FrameTiming> batch) {
    if (batch.isEmpty || remaining == 0) return;
    final samples = <List<int>>[];
    for (final frame in batch) {
      samples.add([
        frame.buildDuration.inMicroseconds,
        frame.rasterDuration.inMicroseconds,
      ]);
      if (--remaining == 0) {
        scheduler.removeTimingsCallback(report);
        break;
      }
    }
    stdout.writeln(
      'EX_PILI_FRAMES ${jsonEncode({
        'timeMs': DateTime.now().millisecondsSinceEpoch,
        'buildRasterUs': samples,
      })}',
    );
  }

  scheduler.addTimingsCallback(report);
}
