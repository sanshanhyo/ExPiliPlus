import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models/model_video.dart';
import 'package:ex_piliplus/models_new/video/video_shot/data.dart';
import 'package:ex_piliplus/utils/desktop_browsing_preferences.dart';
import 'package:ex_piliplus/utils/id_utils.dart';
import 'package:ex_piliplus/utils/duration_utils.dart';
import 'package:material_ui/material_ui.dart';

String desktopPreviewTimestamp(double fraction, int duration) =>
    DurationUtils.formatDuration(
      (fraction.clamp(0.0, 1.0) * duration).floor(),
    );

/// Match the timestamp-to-frame mapping used by the player seek preview.
int desktopPreviewFrameIndex(
  VideoShotData data,
  double fraction,
  int duration,
) {
  if (data.index.isEmpty || data.totalPerImage <= 0 || data.image.isEmpty) {
    return 0;
  }
  final seconds = (fraction.clamp(0.0, 1.0) * duration).floor();
  var low = 0;
  var high = data.index.length;
  while (low < high) {
    final middle = (low + high) ~/ 2;
    if (data.index[middle] <= seconds) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return (low - 2).clamp(
    0,
    math.min(data.index.length - 1, data.image.length * data.totalPerImage - 1),
  );
}

abstract final class _PreviewCache {
  static final Map<String, VideoShotData> _entries = {};
  static final Map<String, int> _cids = {};
  static int _activeRequests = 0;
  static const _capacity = 48;
  static const _concurrency = 2;

  static Future<VideoShotData?> load(
    String bvid,
    int? cid,
    CancelToken cancelToken,
  ) async {
    cid ??= _cids[bvid];
    var key = '$bvid:$cid';
    final cached = _entries.remove(key);
    if (cached != null) {
      _entries[key] = cached;
      return cached;
    }
    if (_activeRequests >= _concurrency || cancelToken.isCancelled) return null;
    _activeRequests++;
    try {
      if (cid == null) {
        final response = await Request().get(
          Api.ab2c,
          queryParameters: {'bvid': bvid},
          cancelToken: cancelToken,
        );
        if (cancelToken.isCancelled || response.data['code'] != 0) return null;
        final pages = response.data['data'];
        if (pages is! List || pages.isEmpty) return null;
        cid = pages.first['cid'] as int?;
        if (cid == null) return null;
        _cids[bvid] = cid;
        while (_cids.length > _capacity) {
          _cids.remove(_cids.keys.first);
        }
        key = '$bvid:$cid';
      }
      final result = await VideoHttp.videoshot(
        bvid: bvid,
        cid: cid,
        cancelToken: cancelToken,
      );
      final data = result.dataOrNull;
      if (cancelToken.isCancelled ||
          data == null ||
          data.image.isEmpty ||
          data.imgXLen <= 0 ||
          data.imgYLen <= 0) {
        return null;
      }
      _entries[key] = data;
      while (_entries.length > _capacity) {
        _entries.remove(_entries.keys.first);
      }
      return data;
    } catch (_) {
      // A missing preview or a cancelled hover keeps the original cover visible.
      return null;
    } finally {
      _activeRequests--;
    }
  }
}

/// A still image from Bilibili's progress thumbnails. No player is created.
/// Unmounting cancels the metadata request and releases its image stream.
class DesktopVideoPreview extends StatelessWidget {
  const DesktopVideoPreview({
    super.key,
    required this.videoItem,
    required this.fraction,
  });

  final BaseVideoItemModel videoItem;
  final double fraction;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: DesktopBrowsingPreferences.revision,
    builder: (context, _) => DesktopBrowsingPreferences.hoverPreview
        ? _DesktopVideoPreview(videoItem: videoItem, fraction: fraction)
        : const SizedBox.shrink(),
  );
}

class _DesktopVideoPreview extends StatefulWidget {
  const _DesktopVideoPreview({
    required this.videoItem,
    required this.fraction,
  });

  final BaseVideoItemModel videoItem;
  final double fraction;

  @override
  State<_DesktopVideoPreview> createState() => _DesktopVideoPreviewState();
}

class _DesktopVideoPreviewState extends State<_DesktopVideoPreview> {
  final _cancelToken = CancelToken();
  VideoShotData? _data;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageInfo? _imageInfo;
  String? _spriteUrl;
  Timer? _spriteTimer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final video = widget.videoItem;
    final bvid =
        video.bvid ?? (video.aid == null ? null : IdUtils.av2bv(video.aid!));
    if (bvid == null) return;
    final data = await _PreviewCache.load(bvid, video.cid, _cancelToken);
    if (!mounted || data == null) return;
    _data = data;
    _resolveSprite();
  }

  @override
  void didUpdateWidget(_DesktopVideoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Let a quick pointer move settle before downloading a different sheet.
    _spriteTimer?.cancel();
    _spriteTimer = Timer(const Duration(milliseconds: 120), _resolveSprite);
  }

  void _resolveSprite() {
    final data = _data;
    if (data == null) return;
    final frame = desktopPreviewFrameIndex(
      data,
      widget.fraction,
      widget.videoItem.duration,
    );
    final url = data.image[frame ~/ data.totalPerImage];
    if (url == _spriteUrl) return;
    _spriteUrl = url;
    _removeImageListener();
    _imageInfo?.dispose();
    _imageInfo = null;
    final stream = CachedNetworkImageProvider(url).resolve(
      createLocalImageConfiguration(context),
    );
    final listener = ImageStreamListener(
      (info, _) {
        if (!mounted) {
          info.dispose();
          return;
        }
        setState(() {
          _imageInfo?.dispose();
          _imageInfo = info;
        });
      },
      onError: (Object _, StackTrace? _) {},
    );
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
    if (mounted) setState(() {});
  }

  void _removeImageListener() {
    if (_listener case final listener?) {
      _stream?.removeListener(listener);
    }
    _stream = null;
    _listener = null;
  }

  @override
  void dispose() {
    _cancelToken.cancel('Hover ended');
    _spriteTimer?.cancel();
    _removeImageListener();
    _imageInfo?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final image = _imageInfo?.image;
    if (data == null || image == null) return const SizedBox.shrink();
    final frame = desktopPreviewFrameIndex(
      data,
      widget.fraction,
      widget.videoItem.duration,
    );
    if (data.image[frame ~/ data.totalPerImage] != _spriteUrl) {
      return const SizedBox.shrink();
    }
    final localFrame = frame % data.totalPerImage;
    final frameWidth = data.imgXSize > 0
        ? data.imgXSize
        : image.width / data.imgXLen;
    final frameHeight = data.imgYSize > 0
        ? data.imgYSize
        : image.height / data.imgYLen;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: _SpritePainter(
              image,
              Rect.fromLTWH(
                (localFrame % data.imgXLen) * frameWidth,
                (localFrame ~/ data.imgXLen) * frameHeight,
                frameWidth,
                frameHeight,
              ),
            ),
          ),
          Positioned(
            top: 8,
            left: 8,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xB3000000),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                child: Text(
                  desktopPreviewTimestamp(
                    widget.fraction,
                    widget.videoItem.duration,
                  ),
                  style: const TextStyle(fontSize: 11, color: Colors.white),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              value: widget.fraction,
              minHeight: 3,
              color: Theme.of(context).colorScheme.primary,
              backgroundColor: const Color(0x66000000),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpritePainter extends CustomPainter {
  const _SpritePainter(this.image, this.source);
  final ui.Image image;
  final Rect source;

  @override
  void paint(Canvas canvas, Size size) {
    final fitted = applyBoxFit(BoxFit.cover, source.size, size);
    final crop = Alignment.center.inscribe(fitted.source, source);
    final destination = Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & size,
    );
    canvas.drawImageRect(
      image,
      crop,
      destination,
      Paint()..filterQuality = FilterQuality.low,
    );
  }

  @override
  bool shouldRepaint(_SpritePainter oldDelegate) =>
      oldDelegate.image != image || oldDelegate.source != source;
}
