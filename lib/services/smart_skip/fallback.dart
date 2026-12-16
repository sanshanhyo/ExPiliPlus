import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';

/// Keeps community segments authoritative and supplements a missing ad result.
abstract final class SmartSkipFallback {
  static Future<List<SegmentItemModel>> resolveDownload({
    required LoadingState<List<SegmentItemModel>> mirror,
    required List<SegmentItemModel> cached,
    required Future<List<SegmentItemModel>> Function() detectLocal,
    bool Function()? cancelled,
    bool Function()? localEnabled,
    Set<String>? enabledCommunityCategories,
  }) async {
    final community = cached.where((item) => !item.isLocal).toList();
    final result = await resolve(
      mirror: mirror is Success<List<SegmentItemModel>>
          ? mirror
          : Success(community),
      detectLocal: detectLocal,
      cancelled: cancelled,
      localEnabled: localEnabled,
      enabledCommunityCategories: enabledCommunityCategories,
    );
    if (cancelled?.call() == true) return const [];
    if (mirror is Success<List<SegmentItemModel>>) return result;
    if (localEnabled?.call() == false) return community;
    final local = result.where((item) => item.isLocal).toList();
    final retained = cached.where(
      (item) =>
          item.isLocal &&
          !local.any(
            (fresh) =>
                fresh.segment[0] < item.segment[1] &&
                item.segment[0] < fresh.segment[1],
          ),
    );
    return merge(
      community,
      [...retained, ...local],
      enabledCommunityCategories: enabledCommunityCategories,
    );
  }

  static bool hasAdResult(
    List<SegmentItemModel> segments, {
    Set<String>? enabledCommunityCategories,
  }) => segments.any(
    (item) =>
        item.category == 'sponsor' &&
        (enabledCommunityCategories == null ||
            enabledCommunityCategories.contains(item.category)) &&
        item.actionType != 'poi' &&
        ((item.actionType == 'full' &&
                item.segment.length == 2 &&
                item.segment[0] == 0 &&
                item.segment[1] == 0) ||
            (item.segment.length == 2 && item.segment[1] > item.segment[0])),
  );

  static Future<List<SegmentItemModel>> resolve({
    required LoadingState<List<SegmentItemModel>> mirror,
    required Future<List<SegmentItemModel>> Function() detectLocal,
    bool Function()? cancelled,
    bool Function()? localEnabled,
    Set<String>? enabledCommunityCategories,
  }) async {
    if (cancelled?.call() == true) return const [];
    final community = mirror is Success<List<SegmentItemModel>>
        ? mirror.response
        : const <SegmentItemModel>[];
    if (hasAdResult(
      community,
      enabledCommunityCategories: enabledCommunityCategories,
    )) {
      return community;
    }
    if (localEnabled?.call() == false) return community;
    try {
      final local = await detectLocal();
      if (cancelled?.call() == true) return const [];
      if (localEnabled?.call() == false) return community;
      return merge(
        community,
        local,
        enabledCommunityCategories: enabledCommunityCategories,
      );
    } catch (_) {
      return cancelled?.call() == true ? const [] : community;
    }
  }

  static List<SegmentItemModel> merge(
    List<SegmentItemModel> community,
    List<SegmentItemModel> local, {
    Set<String>? enabledCommunityCategories,
  }) => [
    ...community,
    for (final item in local)
      if (!community.any(
        (existing) =>
            (enabledCommunityCategories == null ||
                enabledCommunityCategories.contains(existing.category)) &&
            existing.segment.length == 2 &&
            existing.segment[1] > existing.segment[0] &&
            existing.segment[0] < item.segment[1] &&
            item.segment[0] < existing.segment[1],
      ))
        item,
  ]..sort((a, b) => a.segment[0].compareTo(b.segment[0]));
}
