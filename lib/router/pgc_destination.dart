/// A discovery card can carry an episode ID solely to identify its work.
/// Explicit playback, history and episode links bypass this destination.
abstract final class PgcDestination {
  static const path = '/pgcDetail';

  static int? id(Object? value) {
    final number = value is int ? value : int.tryParse(value?.toString() ?? '');
    return number != null && number > 0 ? number : null;
  }

  static final _posterId = RegExp(r'(?:^|/)(ep|ss)/?(\d+)(?:/|$)');

  static ({int? seasonId, int? epId})? poster(String? url) {
    if (url == null) return null;
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final match = _posterId.firstMatch(uri.path);
    final season =
        id(uri.queryParameters['season_id']) ??
        (match?[1] == 'ss' ? id(match?[2]) : null);
    if (season != null) return (seasonId: season, epId: null);
    final episode =
        id(uri.queryParameters['ep_id']) ??
        (match?[1] == 'ep' ? id(match?[2]) : null);
    return episode == null ? null : (seasonId: null, epId: episode);
  }

  static String? browse({
    required bool mobile,
    Object? seasonId,
    int? epId,
  }) {
    if (!mobile) return null;
    final season = id(seasonId);
    final episode = id(epId);
    if (season == null && episode == null) return null;
    return Uri(
      path: path,
      queryParameters: {
        if (season != null) 'seasonId': '$season',
        if (episode != null) 'epId': '$episode',
      },
    ).toString();
  }

  static bool isSeasonPreview({
    required bool isSeason,
    int? progress,
    bool off = false,
    bool viewLater = false,
  }) => isSeason && progress == null && !off && !viewLater;
}
