import 'package:ex_piliplus/services/followed_uploader_filter.dart';
import 'package:flutter_test/flutter_test.dart';

/// Uses the production scheduler with local responses. Network latency stays
/// outside the measured synchronous publication path.
Future<Map<String, Object>> measureFollowedUploaderFilter() async {
  const authors = 500;
  const samples = 31;
  final account = Object();
  final mids = List.generate(authors, (index) => index + 1);
  final report = <String, Object>{'authors': authors, 'samples': samples};

  for (final mode in ['disabled', 'cold', 'warm']) {
    final durations = <double>[];
    final requestCounts = <int>[];
    var peak = 0;
    for (var sample = -5; sample < samples; sample++) {
      var clock = DateTime.utc(2026, 12, 12);
      var requests = 0;
      var active = 0;
      final filter = FollowedUploaderFilter(
        now: () => clock,
        scope: () => FollowedUploaderScope(
          account: account,
          targets: mode == 'disabled' ? const {} : const {42},
        ),
        fetch: (_, _, _) async {
          requests++;
          active++;
          if (active > peak) peak = active;
          await Future<void>.value();
          active--;
          return const VisibleFollowingPage([42], total: 1);
        },
      );
      try {
        if (mode == 'warm') {
          // Simulate previously viewed pages across the request-budget windows.
          // Setup stays outside timing, and production queue limits stay intact.
          for (var start = 0; start < mids.length; start += 32) {
            final page = mids.skip(start).take(32);
            filter.observe(page);
            await Future<void>.delayed(Duration.zero);
            filter.unobserve(page);
            clock = clock.add(const Duration(minutes: 1));
          }
          requests = 0;
        }
        final measuredMids = mids;
        final watch = Stopwatch()..start();
        filter.observe(measuredMids);
        for (final mid in measuredMids) {
          filter.isHidden(mid);
        }
        watch.stop();
        await Future<void>.delayed(Duration.zero);
        if (sample >= 0) {
          durations.add(watch.elapsedMicroseconds / 1000);
          requestCounts.add(requests);
        }
        expect(requests, mode == 'cold' ? 32 : 0);
        expect(peak, lessThanOrEqualTo(2));
      } finally {
        filter.dispose();
      }
    }
    final sorted = durations.toList()..sort();
    report[mode] = {
      'measured_authors': authors,
      'p50_ms': sorted[(sorted.length * .5).ceil() - 1],
      'p95_ms': sorted[(sorted.length * .95).ceil() - 1],
      'max_ms': sorted.last,
      'samples_ms': durations,
      'requests_per_sample': requestCounts,
      'peak_concurrency': peak,
    };
  }
  return report;
}
