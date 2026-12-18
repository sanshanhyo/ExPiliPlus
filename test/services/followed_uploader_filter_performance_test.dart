import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/support/followed_uploader_filter_performance.dart';

void main() {
  test(
    'disabled, cold and warm filtering keep synchronous work bounded',
    () async {
      final report = await measureFollowedUploaderFilter();
      for (final mode in ['disabled', 'cold', 'warm']) {
        final timings = report[mode] as Map;
        final p95 = timings['p95_ms'] as double;
        expect(p95.isFinite, true);
        expect(p95, lessThan(32));
      }
      debugPrint('followedUploaderFilterPerformance ${jsonEncode(report)}');
    },
  );
}
