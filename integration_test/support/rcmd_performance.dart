import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/rcmd_source.dart';
import 'package:ex_piliplus/models/model_video.dart';
import 'package:ex_piliplus/pages/rcmd/controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// Measures production recommendation filtering and publication with local data.
/// Controller construction, fixture preparation and assertions are outside timing.
Future<List<Duration>> measureRecommendationRefresh() async {
  const warmupCount = 5;
  const sampleCount = 31;
  final pages = List.generate(
    3,
    (page) => List<BaseVideoItemModel>.generate(
      30,
      (index) => _Video(page * 30 + index + 1),
    ),
  );
  final followerCounts = {
    for (var mid = 1; mid <= 90; mid++)
      mid: mid >= 61 && mid <= 75 ? 1000 : 999,
  };
  final expectedMids = List.generate(15, (index) => 61 + index);
  final samples = <Duration>[];

  for (var iteration = 0; iteration < warmupCount + sampleCount; iteration++) {
    final requestedPages = <int>[];
    final queriedMids = <int>{};
    final lookupTimeouts = <Duration?>[];
    final controller =
        RcmdController(
            // This workload measures the three-page follower-filter budget.
            // Desktop viewport refill has an intentional delay and stops after
            // two consecutive empty pages. Mixing it in invalidates the timing.
            useDesktopFeed: false,
            source: RcmdSource.web,
            minUpFollowerCount: 1000,
            fetchPage: (source, page) async {
              requestedPages.add(page);
              return Success(pages[page]);
            },
            lookupFollowers: (mids, {timeout}) async {
              queriedMids.addAll(mids);
              lookupTimeouts.add(timeout);
              return {for (final mid in mids) mid: followerCounts[mid]!};
            },
          )
          ..page = 0
          ..enableSaveLastData = false
          ..savedRcmdTip = false;
    final stopwatch = Stopwatch();

    try {
      stopwatch.start();
      await controller.queryData();
      stopwatch.stop();

      expect(requestedPages, [0, 1, 2]);
      expect(queriedMids, followerCounts.keys.toSet());
      expect(lookupTimeouts, hasLength(3));
      for (final timeout in lookupTimeouts) {
        expect(timeout, isNotNull);
        expect(timeout!, lessThanOrEqualTo(const Duration(seconds: 2)));
        expect(timeout, greaterThanOrEqualTo(Duration.zero));
      }
      expect(
        controller.loadingState.value.dataOrNull?.map((item) => item.owner.mid),
        expectedMids,
      );
      expect(controller.page, 3);
      expect(controller.isLoading, isFalse);
      expect(controller.followerFilterPaused, isFalse);

      if (iteration >= warmupCount) samples.add(stopwatch.elapsed);
    } finally {
      stopwatch.stop();
      controller.onClose();
    }
  }

  return samples;
}

class _Owner extends BaseOwner {
  _Owner(int mid) {
    this.mid = mid;
    name = 'Uploader $mid';
  }
}

class _Video extends BaseVideoItemModel {
  _Video(int mid) {
    aid = mid;
    owner = _Owner(mid);
    title = 'Recommendation $mid';
  }
}
