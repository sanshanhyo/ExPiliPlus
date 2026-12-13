import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:ex_piliplus/services/desktop_watch_history.dart';
import 'package:ex_piliplus/utils/desktop_browsing_preferences.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

class DesktopCoverWatchOverlay extends StatelessWidget {
  const DesktopCoverWatchOverlay({
    super.key,
    required this.watchKey,
    required this.hovered,
    this.cid,
    this.duration = 0,
    this.badge,
    this.rightInset = 8,
    this.history,
  });

  final String? watchKey;
  final bool hovered;
  final int? cid;
  final int duration;
  final String? badge;
  final double rightInset;
  final DesktopWatchHistory? history;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: DesktopBrowsingPreferences.revision,
    builder: (context, _) {
      final key = watchKey;
      if (key == null || !DesktopBrowsingPreferences.coverProgress) {
        return _buildOverlay(context, null);
      }
      final index = history ?? DesktopWatchHistory.instance;
      return ListenableBuilder(
        listenable: index,
        builder: (context, _) => _buildOverlay(
          context,
          index.progressFor(key, cid: cid, duration: duration),
        ),
      );
    },
  );

  Widget _buildOverlay(BuildContext context, DesktopCoverProgress? progress) {
    final finished = progress?.finished == true;
    if (progress == null && badge == null) return const SizedBox.shrink();

    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (finished)
            AnimatedContainer(
              duration: DesktopMotion.durationOf(context, DesktopMotion.exit),
              curve: DesktopMotion.curve,
              color: hovered ? Colors.transparent : const Color(0x56000000),
            ),
          if (badge != null || finished)
            Positioned(
              top: 8,
              right: rightInset,
              left: 8,
              child: Row(
                spacing: 5,
                children: [
                  if (badge case final text?)
                    Flexible(child: _CoverBadge(text)),
                  if (finished)
                    Flexible(child: _CoverBadge(context.l10n.downloadWatched)),
                ],
              ),
            ),
          if (progress case final watch?)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: VideoProgressIndicator(
                color: ColorScheme.of(context).primary,
                backgroundColor: const Color(0x70000000),
                radius: Style.imgRadius.x,
                height: 2.5,
                progress: watch.fraction,
              ),
            ),
        ],
      ),
    );
  }
}

class _CoverBadge extends StatelessWidget {
  const _CoverBadge(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xD9202020),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 11,
          color: Colors.white,
          height: 1.2,
        ),
      ),
    ),
  );
}
