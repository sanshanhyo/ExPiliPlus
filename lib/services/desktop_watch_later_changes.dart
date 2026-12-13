import 'dart:async';

typedef DesktopWatchLaterRemoval = ({int mid, int aid, String? bvid});

/// Lets mounted cards clear their saved indicator after removal in the panel.
abstract final class DesktopWatchLaterChanges {
  static final _removals =
      StreamController<DesktopWatchLaterRemoval>.broadcast();

  static Stream<DesktopWatchLaterRemoval> get removals => _removals.stream;

  static void didRemove({required int mid, required int aid, String? bvid}) {
    _removals.add((mid: mid, aid: aid, bvid: bvid));
  }
}
