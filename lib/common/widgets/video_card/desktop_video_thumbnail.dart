import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/video_card/desktop_cover_watch_overlay.dart';
import 'package:ex_piliplus/models_new/space/space_archive/item.dart';
import 'package:ex_piliplus/services/desktop_watch_history.dart';
import 'package:material_ui/material_ui.dart';

/// Desktop cards share physical decode bounds, independent of their metadata.
class DesktopVideoThumbnail extends StatelessWidget {
  const DesktopVideoThumbnail({
    super.key,
    required this.src,
    required this.size,
    this.watchKey,
    this.cid,
    this.duration = 0,
  });

  factory DesktopVideoThumbnail.archive(
    SpaceArchiveItem item,
    Size size, {
    bool hasProgress = false,
  }) {
    final id = int.tryParse(item.param ?? '');
    return DesktopVideoThumbnail(
      src: item.cover,
      size: size,
      watchKey: hasProgress
          ? null
          : item.goto == 'bangumi'
          ? desktopWatchHistoryKey(episodeId: id)
          : desktopWatchHistoryKey(
              aid: item.goto == 'av' ? id : null,
              bvid: item.bvid,
            ),
      cid: item.cid,
      duration: item.duration,
    );
  }

  static const ratio = Style.aspectRatio16x9;
  static const radius = Style.mdRadius;
  final String? src;
  final Size size;
  final String? watchKey;
  final int? cid;
  final int duration;

  @override
  Widget build(BuildContext context) {
    final image = NetworkImgLayer(
      key: ValueKey(src),
      src: src,
      width: size.width,
      height: size.height,
      type: .emote,
      desktopMotion: true,
      sourceAspectRatio: ratio,
    );
    // Preview cards handle hover and progress outside the thumbnail.
    if (watchKey == null) return image;
    return Stack(
      fit: StackFit.expand,
      children: [
        image,
        _HoverProgress(watchKey: watchKey!, cid: cid, duration: duration),
      ],
    );
  }
}

class _HoverProgress extends StatefulWidget {
  const _HoverProgress({
    required this.watchKey,
    required this.cid,
    required this.duration,
  });
  final String watchKey;
  final int? cid;
  final int duration;

  @override
  State<_HoverProgress> createState() => _HoverProgressState();
}

class _HoverProgressState extends State<_HoverProgress> {
  bool hovered = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => hovered = true),
    onExit: (_) => setState(() => hovered = false),
    child: DesktopCoverWatchOverlay(
      watchKey: widget.watchKey,
      hovered: hovered,
      cid: widget.cid,
      duration: widget.duration,
    ),
  );
}
