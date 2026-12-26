part of 'view.dart';

class MobileAudioPlayer extends StatefulWidget {
  const MobileAudioPlayer({
    super.key,
    required this.controller,
    required this.actions,
    required this.onMore,
    required this.onSettings,
    required this.onSeek,
  });
  final AudioController controller;
  final Widget Function(DetailItem item) actions;
  final VoidCallback onMore;
  final VoidCallback onSettings;
  final ValueChanged<int> onSeek;
  @override
  State<MobileAudioPlayer> createState() => _MobileAudioState();
}

class _MobileAudioState extends State<MobileAudioPlayer> {
  AudioController get c => widget.controller;
  bool queue = false;
  late bool flow =
      GStorage.setting.get(SettingBoxKey.audioFlowBackground) == true;
  late final double maxVolume = Pref.playerVolume.clamp(100.0, 300.0);
  late double volume = Pref.playerVolume.clamp(0.0, maxVolume);
  late final Map? args = ModalRoute.of(context)?.settings.arguments as Map?;

  void _toggleQueue() => setState(() => queue = !queue);
  void _back() {
    if (queue) {
      _toggleQueue();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final routeArgs = args;
    return PopScope(
      canPop: !queue,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && queue) _toggleQueue();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Obx(() {
          final item = c.audioItem.value;
          final initial = routeArgs?['initialCover'] as String?;
          final cover = item?.arc.cover.http2https ?? initial ?? '';
          final tag = item == null || routeArgs?['oid'] == item.item.oid.toInt()
              ? (routeArgs?['coverHeroTag'] as String?)
              : null;
          return AudioBackdrop(
            url: cover,
            flow: flow,
            child: SafeArea(
              minimum: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
              child: Column(
                children: [
                  _header(item),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (ctx, box) {
                        final wide = box.maxWidth > box.maxHeight * 1.22;
                        final controls = _controls(
                          compact: box.maxHeight < 500,
                        );
                        if (wide) {
                          return Row(
                            children: [
                              Expanded(child: _stage(item, cover, tag)),
                              const SizedBox(width: 22),
                              Expanded(
                                child: SingleChildScrollView(child: controls),
                              ),
                            ],
                          );
                        }
                        return Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 560),
                            child: Column(
                              children: [
                                Expanded(child: _stage(item, cover, tag)),
                                controls,
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _header(DetailItem? item) {
    final loc = context.l10n;
    return SizedBox(
      height: 54,
      child: Row(
        children: [
          _button(
            Icons.keyboard_arrow_down_rounded,
            loc.commonCollapse,
            _back,
            size: 34,
          ),
          Expanded(
            child: Text(
              queue ? loc.commonPlaylist : loc.playerNowPlaying,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ),
          _button(
            Icons.more_horiz_rounded,
            loc.feedMoreActions,
            () => _details(item),
          ),
        ],
      ),
    );
  }

  void _details(DetailItem? item) {
    final loc = context.l10n;
    showGlassSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * .78,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item != null) ...[
                  SelectionText(
                    item.arc.title,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (item.arc.hasDesc()) SelectionText(item.arc.desc),
                  const SizedBox(height: 8),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    children: [
                      Text(NumUtils.numFormat(item.stat.view)),
                      if (item.arc.publish.toInt() > 0)
                        Text(
                          DateFormatUtils.dateFormat(
                            item.arc.publish.toInt(),
                            long: DateFormatUtils.longFormatD,
                          ),
                        ),
                      if (item.arc.displayedOid.isNotEmpty)
                        TextButton(
                          onPressed: () =>
                              Utils.copyText(item.arc.displayedOid),
                          child: Text(item.arc.displayedOid),
                        ),
                    ],
                  ),
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.15,
                    child: widget.actions(item),
                  ),
                ],
                if (c.isUgc && c.segmentProgressList.isNotEmpty)
                  ListTile(
                    leading: const Icon(MdiIcons.advertisements),
                    title: Text(loc.playerSegmentInfo),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      c.showSBDetail();
                    },
                  ),
                if (c.isUgc)
                  ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: Text(loc.playerPlaybackInfo),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      widget.onMore();
                    },
                  ),
                StatefulBuilder(
                  builder: (ctx, update) => SwitchListTile(
                    secondary: const Icon(Icons.gradient_rounded),
                    title: Text(loc.audioFlowBackground),
                    value: flow,
                    onChanged: (value) {
                      setState(() => flow = value);
                      update(() {});
                      GStorage.setting.put(
                        SettingBoxKey.audioFlowBackground,
                        value,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _stage(DetailItem? item, String cover, String? tag) {
    final effects = VisualEffects.of(context);
    return LayoutBuilder(
      builder: (ctx, box) {
        final width = box.maxWidth;
        final height = box.maxHeight;
        if (height < 1) return const SizedBox.shrink();
        final side = min(width - 16, (height - 92).clamp(0.0, 460.0));
        final top = ((height - side - 86) / 2).clamp(0.0, 50.0);
        final duration = effects.duration(310);
        final collapsed = queue || side < 70;
        return ClipRect(
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: duration,
                curve: Curves.easeOutCubic,
                left: collapsed ? 0 : (width - side) / 2,
                top: collapsed ? 8 : top,
                width: collapsed ? 56 : side,
                height: collapsed ? 56 : side,
                child: _artwork(item, cover, tag, collapsed),
              ),
              AnimatedPositioned(
                duration: duration,
                curve: Curves.easeOutCubic,
                left: collapsed ? 68 : 4,
                right: 0,
                top: collapsed ? 4 : top + side + 14,
                height: collapsed ? 64 : 72,
                child: _trackLabel(item, collapsed),
              ),
              Positioned.fill(
                top: 74,
                child: IgnorePointer(
                  ignoring: !queue,
                  child: AnimatedSwitcher(
                    duration: effects.duration(240),
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween(
                          begin: const Offset(0, .12),
                          end: Offset.zero,
                        ).animate(anim),
                        child: child,
                      ),
                    ),
                    child: queue
                        ? _AudioQueue(controller: c)
                        : const SizedBox.shrink(),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _artwork(DetailItem? item, String cover, String? tag, bool compact) {
    final effects = VisualEffects.of(context);
    Widget art = AnimatedSwitcher(
      duration: effects.duration(290),
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(.2, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
      child: DecoratedBox(
        key: ValueKey(cover),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(compact ? 10 : 20),
          boxShadow: effects.lightweight
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: compact ? .18 : .33),
                    blurRadius: compact ? 10 : 26,
                    offset: Offset(0, compact ? 3 : 12),
                  ),
                ],
        ),
        child: cover.isEmpty
            ? const Center(
                child: Icon(
                  Icons.music_note_rounded,
                  color: Colors.white70,
                  size: 44,
                ),
              )
            : ClipRRect(
                borderRadius: BorderRadius.circular(compact ? 10 : 20),
                child: NetworkImgLayer(
                  src: cover,
                  width: double.infinity,
                  height: double.infinity,
                  quality: 100,
                  borderRadius: BorderRadius.zero,
                ),
              ),
      ),
    );
    if (tag != null) art = Hero(tag: tag, child: art);
    return GestureDetector(
      onTap: cover.isEmpty
          ? null
          : () => PageUtils.imageView(imgList: [SourceModel(url: cover)]),
      child: AnimatedBuilder(
        animation: c.animController,
        child: art,
        builder: (ctx, child) => Transform.scale(
          scale: compact || effects.reduced
              ? 1
              : .88 + .12 * Curves.easeOut.transform(c.animController.value),
          child: child,
        ),
      ),
    );
  }

  Widget _trackLabel(DetailItem? item, bool compact) {
    if (item == null) {
      return const Center(child: GlassMotion.wave(color: Colors.white));
    }
    return Row(
      children: [
        Expanded(
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.25,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.arc.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: compact ? 17 : 22,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (item.owner.hasName())
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Get.toNamed('/member?mid=${item.owner.mid}'),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        item.owner.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: compact ? 14 : 16,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (!compact)
          Obx(
            () => _button(
              c.hasFav.value ? Icons.star_rounded : Icons.star_outline_rounded,
              context.l10n.commonAddToFavorites,
              () => c.showFavBottomSheet(context),
            ),
          ),
      ],
    );
  }

  Widget _button(
    IconData icon,
    String label,
    VoidCallback? onTap, {
    double size = 25,
  }) => IconButton(
    tooltip: label,
    onPressed: onTap,
    style: IconButton.styleFrom(
      backgroundColor: Colors.transparent,
      foregroundColor: Colors.white,
      disabledForegroundColor: Colors.white30,
      minimumSize: const Size.square(44),
      padding: const EdgeInsets.all(5),
    ),
    icon: Icon(icon, size: size),
  );

  Widget _controls({required bool compact}) {
    final loc = context.l10n;
    return Padding(
      padding: EdgeInsets.fromLTRB(6, 0, 6, compact ? 0 : 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Obx(() {
            final total = c.duration.value;
            final pos = c.position.value;
            return Column(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    _slider(
                      current: pos.toDouble(),
                      max: total > 0 ? total.toDouble() : 1,
                      onChanged: total <= 0
                          ? null
                          : (v) {
                              c.isDragging = true;
                              c.position.value = v.round();
                            },
                      onEnd: (v) => widget.onSeek((v * 1000).round()),
                    ),
                    if (c.isUgc && c.segmentProgressList.isNotEmpty)
                      IgnorePointer(
                        child: SegmentProgressBar(
                          height: 4,
                          segments: c.segmentProgressList,
                        ),
                      ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(DurationUtils.formatDuration(pos), style: _time),
                    Text(
                      '−${DurationUtils.formatDuration((total - pos).clamp(0, total))}',
                      style: _time,
                    ),
                  ],
                ),
              ],
            );
          }),
          SizedBox(height: compact ? 3 : 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _button(
                Icons.skip_previous_rounded,
                loc.audioPrevTrack,
                c.playPrev,
                size: 44,
              ),
              Obx(
                () => c.isBuffering.value || !c.mobileReady.value
                    ? const SizedBox.square(
                        dimension: 64,
                        child: Center(
                          child: GlassMotion.wave(
                            size: 40,
                            color: Colors.white,
                          ),
                        ),
                      )
                    : AnimatedBuilder(
                        animation: c.animController,
                        builder: (_, _) => _button(
                          c.animController.value > .5
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          c.animController.value > .5
                              ? loc.commonPause
                              : loc.commonPlay,
                          c.playOrPause,
                          size: 54,
                        ),
                      ),
              ),
              _button(
                Icons.skip_next_rounded,
                loc.audioNextTrack,
                c.playNext,
                size: 44,
              ),
            ],
          ),
          SizedBox(height: compact ? 0 : 12),
          Row(
            children: [
              const Icon(
                Icons.volume_mute_rounded,
                size: 20,
                color: Colors.white70,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  child: Obx(
                    () => _slider(
                      current: volume,
                      max: maxVolume,
                      onChanged: c.mobileReady.value
                          ? (v) {
                              setState(() => volume = v);
                              c.setVolumeCapped(c.player, v / 100);
                            }
                          : null,
                      onEnd: (v) =>
                          GStorage.setting.put(SettingBoxKey.playerVolume, v),
                    ),
                  ),
                ),
              ),
              const Icon(
                Icons.volume_up_rounded,
                size: 20,
                color: Colors.white70,
              ),
            ],
          ),
          SizedBox(height: compact ? 0 : 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              Obx(
                () => _button(
                  c.playMode.value.icon,
                  loc.audioPlaybackMode,
                  widget.onSettings,
                ),
              ),
              _button(
                Icons.schedule_rounded,
                loc.shutdownTitle,
                () => shutdownTimerService
                  ..onPause ??= c.onPause
                  ..isPlaying ??= c.isPlaying
                  ..showScheduleExitDialog(context, isFullScreen: false),
              ),
              _button(
                queue
                    ? Icons.queue_music_rounded
                    : Icons.format_list_bulleted_rounded,
                loc.commonPlaylist,
                c.playlist == null ? null : _toggleQueue,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static const _time = TextStyle(
    color: Colors.white70,
    fontSize: 13,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  Widget _slider({
    required double current,
    required double max,
    required ValueChanged<double>? onChanged,
    required ValueChanged<double> onEnd,
  }) => SizedBox(
    height: 40,
    child: SliderTheme(
      data: SliderTheme.of(context).copyWith(
        thumbShape: const GlassSliderThumb(),
        trackHeight: 5,
        activeTrackColor: Colors.white,
        inactiveTrackColor: Colors.white24,
        disabledActiveTrackColor: Colors.white30,
        disabledInactiveTrackColor: Colors.white24,
        thumbColor: Colors.white,
        overlayColor: Colors.white12,
      ),
      child: Slider(
        padding: EdgeInsets.zero,
        max: max,
        value: current.clamp(0.0, max),
        onChanged: onChanged,
        onChangeEnd: onEnd,
      ),
    ),
  );
}

/// Dragging changes the local listening queue only; keep playback attached to
/// the same item even when an earlier row crosses the playhead.
int reorderAudioQueue<T>(List<T> tracks, int current, int from, int to) {
  if (from == to) return current;
  tracks.insert(to, tracks.removeAt(from));
  if (current == from) return to;
  if (from < current && to >= current) return current - 1;
  if (from > current && to <= current) return current + 1;
  return current;
}

class _AudioQueue extends StatefulWidget {
  const _AudioQueue({required this.controller});
  final AudioController controller;
  @override
  State<_AudioQueue> createState() => _AudioQueueState();
}

class _AudioQueueState extends State<_AudioQueue> {
  AudioController get c => widget.controller;
  late final scroll = ScrollController(
    initialScrollOffset: 60.0 * (c.index ?? 0),
  );
  bool loading = false;
  bool dragging = false;
  List<DetailItem>? dragSource;
  int dragLength = 0;
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> _page(bool prev) async {
    if (loading || dragging || !mounted) return;
    loading = true;
    try {
      if (prev) {
        await c.loadPrev(context);
      } else {
        await c.loadNext(context);
      }
    } finally {
      loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tracks = c.playlist;
    if (tracks == null || tracks.isEmpty) return const SizedBox.shrink();
    final loc = context.l10n;
    Widget list = ReorderableListView.builder(
      scrollController: scroll,
      buildDefaultDragHandles: false,
      padding: EdgeInsets.zero,
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: tracks.length,
      onReorderStart: (_) {
        dragging = true;
        dragSource = tracks;
        dragLength = tracks.length;
      },
      onReorderEnd: (_) {
        dragging = false;
      },
      onReorderItem: (from, to) {
        if (!identical(dragSource, c.playlist) ||
            tracks.length != dragLength ||
            c.index == null) {
          return;
        }
        setState(() => c.index = reorderAudioQueue(tracks, c.index!, from, to));
      },
      proxyDecorator: (child, _, _) => Material(
        color: Colors.transparent,
        child: GlassSurface(radius: 14, color: Colors.black54, child: child),
      ),
      itemBuilder: (_, i) {
        if (i == tracks.length - 1) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _page(false);
          });
        }
        final track = tracks[i];
        final active = i == c.index;
        final tint = active
            ? Colors.white
            : Colors.white.withValues(alpha: .88);
        final title = Text(
          track.arc.title,
          style: TextStyle(
            color: tint,
            fontSize: 15,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
        final cover = ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Stack(
            alignment: Alignment.center,
            children: [
              NetworkImgLayer(
                src: track.arc.cover.http2https,
                width: 40,
                height: 40,
              ),
              if (active)
                const ColoredBox(
                  color: Colors.black54,
                  child: SizedBox.square(
                    dimension: 40,
                    child: Center(
                      child: GlassMotion.wave(color: Colors.white, size: 23),
                    ),
                  ),
                ),
            ],
          ),
        );
        final end = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!active)
              IconButton(
                tooltip: loc.commonRemove,
                icon: const Icon(
                  Icons.close_rounded,
                  color: Colors.white70,
                  size: 19,
                ),
                onPressed: () {
                  if (!identical(c.playlist, tracks) ||
                      c.index == null ||
                      i == c.index ||
                      i >= tracks.length ||
                      !identical(tracks[i], track)) {
                    return;
                  }
                  setState(() {
                    if (i < c.index!) c.index = c.index! - 1;
                    tracks.removeAt(i);
                  });
                },
              ),
            ReorderableDragStartListener(
              index: i,
              child: const SizedBox(
                width: 32,
                height: 48,
                child: Icon(
                  Icons.drag_handle_rounded,
                  color: Colors.white60,
                  size: 20,
                ),
              ),
            ),
          ],
        );
        Widget row;
        if (track.parts.length > 1) {
          row = ExpansionTile(
            initiallyExpanded: active,
            leading: cover,
            title: title,
            trailing: end,
            minTileHeight: 60,
            tilePadding: const EdgeInsets.symmetric(horizontal: 6),
            shape: const Border(),
            collapsedShape: const Border(),
            children: [
              for (final part in track.parts)
                ListTile(
                  contentPadding: const EdgeInsets.only(left: 60, right: 10),
                  dense: true,
                  title: Text(
                    part.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: active && part.subId == c.subId.firstOrNull
                          ? Colors.white
                          : Colors.white70,
                    ),
                  ),
                  onTap: () {
                    if (!active || part.subId != c.subId.firstOrNull) {
                      c.playIndex(i, subId: [part.subId]);
                    }
                  },
                ),
            ],
          );
        } else {
          row = ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 6),
            minTileHeight: 60,
            leading: cover,
            title: title,
            trailing: end,
            onTap: () {
              if (!active) c.playIndex(i);
            },
          );
        }
        return Material(
          key: ObjectKey(track),
          color: active ? Colors.white12 : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: row,
        );
      },
    );
    if (!c.reachStart) {
      list = refreshIndicator(
        onRefresh: () => _page(true),
        isClampingScrollPhysics: true,
        child: list,
      );
    }
    return Column(
      children: [
        SizedBox(
          height: 44,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  loc.audioTrackCount(tracks.length),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              glassPopupButton<ListOrder>(
                icon: const Icon(Icons.sort_rounded, color: Colors.white),
                tooltip: loc.commonSort,
                initialValue: c.order,
                onSelected: (value) {
                  if (value == c.order) return;
                  c.onChangeOrder(value);
                  if (scroll.hasClients) scroll.jumpTo(0);
                  setState(() {});
                },
                itemBuilder: (context) => [
                  for (final e in ListOrder.values)
                    PopupMenuItem(
                      value: e,
                      child: Text(e.localizedTitle(context)),
                    ),
                ],
              ),
            ],
          ),
        ),
        Expanded(child: list),
      ],
    );
  }
}
