import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/video.dart';
import 'package:yuri/models/common/rcmd_source.dart';
import 'package:yuri/models/model_rec_video_item.dart';
import 'package:yuri/models/model_video.dart';
import 'package:yuri/services/up_follower_lookup.dart';
import 'package:yuri/utils/recommend_filter.dart';
import 'package:yuri/utils/storage_pref.dart';

typedef RecommendationPageFetcher =
    Future<LoadingState<List<BaseVideoItemModel>>> Function(
      RcmdSource source,
      int page,
    );

typedef RecommendationFollowerLookup = Future<Map<int, int>> Function(
  Iterable<int> mids, {
  Duration? timeout,
});

/// Both clients use the same source routing and lookup budget. The caller
/// owns the clock so all pages in a refill share one timeout.
class RecommendationRepository {
  RecommendationRepository({
    RecommendationPageFetcher? fetchPage,
    RecommendationFollowerLookup? lookupFollowers,
  }) : fetchPage = fetchPage ?? _fetchRecommendationPage,
       _lookupFollowers =
           lookupFollowers ?? UpFollowerLookup.instance.getFollowerCounts;

  final RecommendationPageFetcher fetchPage;
  final RecommendationFollowerLookup _lookupFollowers;
  static const _followerLookupBudget = Duration(seconds: 2);

  Future<List<BaseVideoItemModel>> load(RcmdSource source, int page) async {
    final response = await fetchPage(source, page);
    return switch (response) {
      Success(:final response) => response,
      final Error error => throw error,
      _ => throw const Error(null),
    };
  }

  // Desktop history keeps these keys across pages. Numeric AIDs can be
  // reused directly and cannot collide with either tagged string fallback.
  static Object? itemKey(BaseVideoItemModel item) {
    final aid = item.aid;
    if (aid != null && aid > 0) return aid;
    final bvid = item.bvid;
    if (bvid != null && bvid.isNotEmpty) return 'bv:$bvid';
    final uri = item is BaseRcmdVideoItemModel ? item.uri : null;
    return uri == null || uri.isEmpty ? null : 'uri:$uri';
  }

  static Future<LoadingState<List<BaseVideoItemModel>>>
  _fetchRecommendationPage(
    RcmdSource source,
    int page,
  ) {
    return switch (source) {
      RcmdSource.app => VideoHttp.rcmdVideoListApp(freshIdx: page),
      // 桌面端：与官方 Windows 客户端一致，每次请求 30 条
      RcmdSource.desktop => VideoHttp.rcmdVideoList(
        freshIdx: page,
        ps: 30,
        desktop: true,
      ),
      RcmdSource.web => VideoHttp.rcmdVideoList(freshIdx: page, ps: 20),
    };
  }

  Future<List<BaseVideoItemModel>> filterFollowers(
    List<BaseVideoItemModel> items,
    int minimum,
    Stopwatch lookupTime,
  ) async {
    if (minimum <= 0 || items.isEmpty) return items;
    final mids = items
        .map((item) => item.owner.mid)
        .whereType<int>()
        .where((mid) => mid > 0)
        .toSet();
    if (mids.isEmpty) return items;
    final remaining = _followerLookupBudget - lookupTime.elapsed;
    Map<int, int> counts;
    lookupTime.start();
    try {
      counts = await _lookupFollowers(
        mids,
        timeout: remaining.isNegative ? Duration.zero : remaining,
      );
    } catch (_) {
      // A failed statistics lookup must not make the recommendation feed vanish.
      return items;
    } finally {
      lookupTime.stop();
    }
    return items.where((item) {
      final followers = counts[item.owner.mid];
      return followers == null || followers < 0 || followers >= minimum;
    }).toList();
  }

  static void reloadFilters() {
    RecommendFilter.minDurationForRcmd = Pref.minDurationForRcmd;
    RecommendFilter.minPlayForRcmd = Pref.minPlayForRcmd;
    RecommendFilter.minLikeRatioForRecommend = Pref.minLikeRatioForRecommend;
    RecommendFilter.exemptFilterForFollowed = Pref.exemptFilterForFollowed;
    RecommendFilter.applyFilterToRelatedVideos =
        Pref.applyFilterToRelatedVideos;
    RecommendFilter.rcmdRegExp = _importedPattern(Pref.banWordForRecommend);
    RecommendFilter.enableFilter =
        RecommendFilter.rcmdRegExp.pattern.isNotEmpty;
    VideoHttp.zoneRegExp = _importedPattern(Pref.banWordForZone);
    VideoHttp.enableFilter = VideoHttp.zoneRegExp.pattern.isNotEmpty;
  }

  static RegExp _importedPattern(String pattern) {
    try {
      return RegExp(pattern, caseSensitive: false);
    } on FormatException {
      return RegExp(RegExp.escape(pattern), caseSensitive: false);
    }
  }
}
