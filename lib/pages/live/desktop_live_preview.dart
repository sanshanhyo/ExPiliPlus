import 'dart:async';

import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/http/browser_ua.dart';
import 'package:ex_piliplus/http/constants.dart';
import 'package:ex_piliplus/http/live.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/live_preview_mode.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/video_utils.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// One queue per application. Never hold it while fetching a signed URL or
/// waiting for the first video frame: either can outlive the current room.
class LivePreviewPool {
  Future<void> _tail = Future.value();
  Object? _owner;
  Future<void> Function()? _dispose;

  Future<void> _enqueue(Future<void> Function() work) {
    final next = _tail.then((_) => work());
    _tail = next.catchError((Object _) {});
    return next;
  }

  Future<void> acquire(
    Object owner,
    Future<Future<void> Function()> Function() start,
  ) {
    _owner = owner;
    return _enqueue(() async {
      if (_owner != owner) return;
      await _clear();
      if (_owner == owner) _dispose = await start();
    });
  }

  // Opening a network stream must never hold the serialized allocation queue.
  // MediaKit.dispose stops native playback independently of its open lock.
  Future<bool> open(Object owner, Future<void> Function() load) async {
    if (!owns(owner)) return false;
    try {
      await load().timeout(const Duration(seconds: 10));
      return owns(owner);
    } catch (_) {
      await release(owner);
      return false;
    }
  }

  bool owns(Object owner) => _owner == owner;

  Future<void> release(Object owner) {
    if (_owner != owner) return Future.value();
    _owner = null;
    return _enqueue(_clear);
  }

  Future<void> _clear() async {
    final dispose = _dispose;
    _dispose = null;
    await dispose?.call();
  }
}

Future<String?> _streamUrl(int roomId) async {
  final data = await LiveHttp.liveRoomInfo(roomId: roomId, qn: 80);
  if (data case Success(:final response) when response.liveStatus == 1) {
    final streams = response.playurlInfo?.playurl?.stream;
    if (streams == null) return null;
    final codecs = streams
        .expand((s) => s.format)
        .expand((f) => f.codec)
        .where((c) => c.urlInfo.isNotEmpty && c.baseUrl.isNotEmpty);
    final codec =
        codecs.where((c) => c.codecName == 'avc').firstOrNull ??
        codecs.firstOrNull;
    if (codec != null) return VideoUtils.getLiveCdnUrl(codec);
  }
  return null;
}

class DesktopLivePreview extends StatefulWidget {
  const DesktopLivePreview({
    super.key,
    required this.roomId,
    required this.hovered,
    required this.visible,
    required this.muted,
    required this.onPlaying,
    this.resolve = _streamUrl,
  });
  final int roomId;
  final bool hovered, visible, muted;
  final ValueChanged<bool> onPlaying;
  final Future<String?> Function(int) resolve;

  @override
  State<DesktopLivePreview> createState() => _DesktopLivePreviewState();
}

class _DesktopLivePreviewState extends State<DesktopLivePreview>
    with WidgetsBindingObserver {
  static final _pool = LivePreviewPool();
  late final StreamSubscription<dynamic> _settings;
  Timer? _delay;
  Object? _ticket;
  VideoController? _video;
  bool _foreground =
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  bool _inTree = true;
  bool _active = false;
  bool _announced = false;
  (int, LivePreviewMode)? _selection;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _settings = GStorage.setting
        .watch(key: SettingBoxKey.desktopLivePreview)
        .listen((_) {
          if (mounted) setState(_sync);
        });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _active =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    _sync();
  }

  @override
  void didUpdateWidget(DesktopLivePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
    if (widget.muted != oldWidget.muted && _video != null) {
      unawaited(_volume(_video!.player));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (mounted) setState(_sync);
  }

  void _sync() {
    final mode = Pref.desktopLivePreview;
    final enabled =
        _foreground &&
        _inTree &&
        _active &&
        widget.visible &&
        widget.roomId > 0 &&
        (mode == LivePreviewMode.automatic ||
            (mode == LivePreviewMode.hover && widget.hovered));
    final next = enabled ? (widget.roomId, mode) : null;
    if (next == _selection) return;
    _selection = next;
    _stop();
    if (next == null) return;
    final ticket = _ticket = Object();
    _delay = Timer(
      Duration(milliseconds: mode == LivePreviewMode.hover ? 800 : 180),
      () => _start(ticket),
    );
  }

  bool _current(Object ticket) => mounted && _ticket == ticket;

  Future<void> _start(Object ticket) async {
    try {
      final url = await widget
          .resolve(widget.roomId)
          .timeout(const Duration(seconds: 6));
      if (!_current(ticket) || url == null) return;
      VideoController? surface;
      await _pool.acquire(ticket, () async {
        final player = await Player.create(
          configuration: const PlayerConfiguration(
            options: {
              'volume': '0',
              'demuxer-max-bytes': '4MiB',
              'network-timeout': '6',
            },
          ),
        );
        StreamSubscription<bool>? completed;
        StreamSubscription<String>? errors;
        Future<void> close() async {
          await completed?.cancel();
          await errors?.cancel();
          await player.dispose();
          _failed(ticket);
        }

        try {
          if (!_current(ticket)) return close;
          await player.setVolume(0);
          player.setMediaHeader(
            userAgent: BrowserUa.pc,
            referer: HttpString.baseUrl,
          );
          final controller = await VideoController.create(player);
          if (!_current(ticket)) return close;
          completed = player.stream.completed.listen((done) {
            if (done) _failed(ticket);
          });
          errors = player.stream.error.listen((_) => _failed(ticket));
          surface = controller;
          return close;
        } catch (_) {
          await close();
          rethrow;
        }
      });
      final video = surface;
      if (video == null || !_current(ticket)) return;
      await _pool.open(ticket, () async {
        await video.player.open(Media(url));
        if (_current(ticket) && _pool.owns(ticket)) await _ready(ticket, video);
      });
    } catch (_) {
      _failed(ticket);
    }
  }

  Future<void> _ready(Object ticket, VideoController controller) async {
    try {
      // Native backends may create a 1x1 placeholder texture before decoding.
      // Keep the poster visible until mpv has supplied real video dimensions.
      final player = controller.player;
      await Future.wait([
        controller.waitUntilFirstFrameRendered,
        if (player.state.width <= 1 || player.state.height <= 1)
          player.stream.size
              .firstWhere((size) => size.$1 > 1 && size.$2 > 1)
              .then<void>((_) {}),
      ]).timeout(const Duration(seconds: 10));
      if (!_current(ticket) || !_pool.owns(ticket)) return;
      setState(() => _video = controller);
      _notify();
      await _volume(controller.player);
    } catch (_) {
      _failed(ticket);
    }
  }

  Future<void> _volume(Player player) async {
    final muted =
        widget.muted ||
        (PlPlayerController.getPlayerStatusIfExists()?.isPlaying ?? false);
    try {
      await player.setVolume(muted ? 0 : 45);
    } catch (_) {
      // A queued mute can race with native teardown.
    }
  }

  void _notify() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_inTree || _announced == (_video != null)) return;
      _announced = _video != null;
      widget.onPlaying(_announced);
    });
  }

  void _failed(Object ticket) {
    if (_current(ticket)) setState(_stop);
  }

  void _stop() {
    _delay?.cancel();
    final old = _ticket;
    _ticket = null;
    if (_video != null) {
      _video = null;
      _notify();
    }
    if (old != null) unawaited(_pool.release(old).catchError((Object _) {}));
  }

  @override
  void deactivate() {
    _inTree = false;
    _selection = null;
    _stop();
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _inTree = true;
    _sync();
    _notify();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _settings.cancel();
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final video = _video;
    return video == null
        ? const SizedBox.shrink()
        : IgnorePointer(
            child: TweenAnimationBuilder<double>(
              key: ObjectKey(video),
              duration: DesktopMotion.durationOf(context),
              tween: Tween(begin: 0, end: 1),
              builder: (_, value, child) =>
                  Opacity(opacity: value, child: child),
              child: FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SimpleVideo(controller: video),
              ),
            ),
          );
  }
}
