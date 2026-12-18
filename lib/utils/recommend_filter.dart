import 'package:ex_piliplus/models/model_video.dart';
import 'package:ex_piliplus/utils/imported_preference.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';

abstract final class RecommendFilter {
  static final _minDurationForRcmd = ImportedPreference<int>(
    () => Pref.minDurationForRcmd,
  );
  static int get minDurationForRcmd => _minDurationForRcmd.value;
  static set minDurationForRcmd(int value) => _minDurationForRcmd.value = value;

  static final _minPlayForRcmd = ImportedPreference<int>(
    () => Pref.minPlayForRcmd,
  );
  static int get minPlayForRcmd => _minPlayForRcmd.value;
  static set minPlayForRcmd(int value) => _minPlayForRcmd.value = value;

  static final _minLikeRatioForRecommend = ImportedPreference<int>(
    () => Pref.minLikeRatioForRecommend,
  );
  static int get minLikeRatioForRecommend => _minLikeRatioForRecommend.value;
  static set minLikeRatioForRecommend(int value) =>
      _minLikeRatioForRecommend.value = value;

  static final _exemptFilterForFollowed = ImportedPreference<bool>(
    () => Pref.exemptFilterForFollowed,
  );
  static bool get exemptFilterForFollowed => _exemptFilterForFollowed.value;
  static set exemptFilterForFollowed(bool value) =>
      _exemptFilterForFollowed.value = value;

  static final _applyFilterToRelatedVideos = ImportedPreference<bool>(
    () => Pref.applyFilterToRelatedVideos,
  );
  static bool get applyFilterToRelatedVideos =>
      _applyFilterToRelatedVideos.value;
  static set applyFilterToRelatedVideos(bool value) =>
      _applyFilterToRelatedVideos.value = value;

  static final _rcmdRegExp = ImportedPreference<RegExp>(
    () => RegExp(Pref.banWordForRecommend, caseSensitive: false),
  );
  static RegExp get rcmdRegExp => _rcmdRegExp.value;
  static set rcmdRegExp(RegExp value) => _rcmdRegExp.value = value;

  static final _enableFilter = ImportedPreference<bool>(
    () => rcmdRegExp.pattern.isNotEmpty,
  );
  static bool get enableFilter => _enableFilter.value;
  static set enableFilter(bool value) => _enableFilter.value = value;

  // (web/app)rcmd
  static bool filterWithExempt(BaseVideoItemModel videoItem) {
    //由于相关视频中没有已关注标签，只能视为非关注视频
    if (videoItem.isFollowed && exemptFilterForFollowed) {
      return false;
    }
    return filterAll(videoItem);
  }

  /// hot/rank/[filterAll]
  static bool filterLikeRatio(int? like, int? view) {
    if (view != null) {
      return (view > -1 && view < minPlayForRcmd) ||
          (like != null &&
              like > -1 &&
              like * 100 < minLikeRatioForRecommend * view);
    }
    return false;
  }

  /// hot/rank/[filterAll]
  static bool filterTitle(String title) {
    return (enableFilter && rcmdRegExp.hasMatch(title));
  }

  /// [filterAll]
  static bool filterDuration(int duration) {
    return duration > 0 && duration < minDurationForRcmd;
  }

  /// related/[filterWithExempt]
  static bool filterAll(BaseVideoItemModel videoItem) {
    return filterDuration(videoItem.duration) ||
        filterLikeRatio(videoItem.stat.like, videoItem.stat.view) ||
        filterTitle(videoItem.title);
  }
}
