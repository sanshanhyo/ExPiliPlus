part of 'view.dart';

class _MobileReader extends StatefulWidget {
  const _MobileReader({
    required this.owner,
    required this.id,
    required this.initialReplies,
  });
  final _ArticlePageState owner;
  final String id;
  final bool initialReplies;

  @override
  State<_MobileReader> createState() => _MobileReaderState();
}

class _MobileReaderState extends State<_MobileReader>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _paper = ReaderPreferences.load();
  final _shelf = ReaderShelf();
  double _progress = 0;
  final _hidden = ValueNotifier(false);
  final _scroll = ScrollController(keepScrollOffset: false);
  late final _tabs = TabController(
    length: 2,
    initialIndex: widget.initialReplies ? 1 : 0,
    vsync: this,
    animationDuration: VisualEffects.read(context).duration(225),
  )..addListener(_onTab);
  late bool _comments = widget.initialReplies;
  bool _opened = false;
  double? _lastSaved;
  bool _hasRead = false;
  ArticleController get _controller => widget.owner.controller;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _onTab() {
    final next = _tabs.index == 1;
    if (_comments == next) return;
    _hidden.value = false;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _comments = next);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) _save();
  }

  void _save() {
    if (_hasRead && _paper.remember && _lastSaved != _progress) {
      _lastSaved = _progress;
      _shelf.save(widget.id, _progress);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _save();
    _tabs.dispose();
    _scroll.dispose();
    _hidden.dispose();
    super.dispose();
  }

  void _restore() {
    if (_opened || _comments) return;
    _opened = true;
    final saved = _shelf.entries()[widget.id] ?? 0.0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _hasRead = true;
      final maxOffset = _scroll.position.maxScrollExtent;
      if (saved > 0 && maxOffset > 0) {
        _scroll.jumpTo(saved.clamp(0.0, 1.0) * maxOffset);
      }
      _updateProgress(_scroll.position);
    });
  }

  void _updateProgress(ScrollMetrics position) {
    final extent = position.maxScrollExtent;
    if (!extent.isFinite || !_hasRead) return;
    _progress = extent > 0 ? (position.pixels / extent).clamp(0.0, 1.0) : 1.0;
  }

  bool _reading(ScrollNotification event) {
    if (event.depth != 0 || event.metrics.axis != Axis.vertical || _comments) {
      return false;
    }
    final pos = event.metrics;
    _updateProgress(pos);
    if (event is ScrollUpdateNotification && event.dragDetails != null) {
      final delta = event.scrollDelta ?? 0;
      if (delta.abs() > .2) {
        _hidden.value = delta > 0 && pos.pixels > 64 && pos.extentAfter > 20;
      }
    }
    if (pos.pixels < 40 || pos.extentAfter < 20) _hidden.value = false;
    if (event is ScrollEndNotification) _save();
    return false;
  }

  Future<void> _options() async {
    await showReaderPreferences(context, _paper, () {
      if (!mounted) return;
      final old = _progress;
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients || _comments) return;
        final max = _scroll.position.maxScrollExtent;
        if (max.isFinite) _scroll.jumpTo(max * old);
      });
    });
    await GStorage.localCache.put(ReaderPreferences.cacheKey, _paper.toMap());
  }

  Widget _actions() => Obx(() {
    final stats = _controller.stats.value;
    if (stats == null) return const SizedBox.shrink();
    final l = context.l10n;
    Widget action(
      String label,
      IconData icon,
      VoidCallback tap, [
      DynamicStat? stat,
    ]) => IconButton(
      tooltip: label,
      icon: Icon(icon, size: 20),
      color: stat?.status == true
          ? Theme.of(context).colorScheme.primary
          : null,
      constraints: const BoxConstraints.tightFor(width: 44, height: 44),
      onPressed: tap,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        action(
          l.commonLike,
          stats.like?.status == true
              ? Icons.thumb_up_rounded
              : Icons.thumb_up_outlined,
          _controller.onLike,
          stats.like,
        ),
        if (stats.favorite != null)
          action(
            l.commonAddToFavorites,
            stats.favorite?.status == true
                ? Icons.star_rounded
                : Icons.star_border_rounded,
            _controller.onFav,
            stats.favorite,
          ),
        action(
          l.commonShare,
          Icons.ios_share_rounded,
          () => ShareUtils.shareText(_controller.url),
        ),
      ],
    );
  });

  Widget _bar(Widget child, {bool bottom = false}) {
    final duration = VisualEffects.of(context).duration(195);
    return ValueListenableBuilder<bool>(
      valueListenable: _hidden,
      child: child,
      builder: (context, hidden, child) {
        final away =
            hidden &&
            !_comments &&
            MediaQuery.viewInsetsOf(context).bottom == 0;
        return IgnorePointer(
          ignoring: away,
          child: AnimatedSlide(
            offset: away ? Offset(0, bottom ? 1 : -1) : Offset.zero,
            duration: duration,
            curve: Curves.easeOutCubic,
            child: child,
          ),
        );
      },
    );
  }

  Widget _page(BuildContext context) {
    final colors = ColorScheme.of(context);
    final l = context.l10n;
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final header = top + 56;
    final owner = widget.owner;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _save();
      },
      child: SelectionTapRegionSurface(
        isScrolling: () =>
            _scroll.hasClients && _scroll.position.isScrollingNotifier.value,
        child: Scaffold(
          backgroundColor: colors.surface,
          resizeToAvoidBottomInset: false,
          body: SafeArea(
            top: false,
            bottom: false,
            child: Stack(
              children: [
                Positioned.fill(
                  bottom: keyboard,
                  child: Obx(() {
                    if (!_controller.isLoaded.value) {
                      if (_controller.loadingState.value case Error(
                        :final errMsg,
                      )) {
                        return Center(
                          child: HttpError(
                            isSliver: false,
                            errMsg: errMsg,
                            onReload: _controller.onReload,
                          ),
                        );
                      }
                      return const Center(child: GlassMotion.dots());
                    }
                    _restore();
                    return TabBarView(
                      controller: _tabs,
                      children: [
                        _ReaderKeepAlive(
                          child:
                              NotificationListener<ScrollMetricsNotification>(
                                onNotification: (e) {
                                  if (e.depth == 0 &&
                                      e.metrics.axis == Axis.vertical &&
                                      !_comments) {
                                    _updateProgress(e.metrics);
                                  }
                                  return false;
                                },
                                child: NotificationListener<ScrollNotification>(
                                  onNotification: _reading,
                                  child: SelectionArea(
                                    child: LayoutBuilder(
                                      builder: (context, box) {
                                        final side = max(
                                          0.0,
                                          (box.maxWidth - 780) / 2,
                                        );
                                        return CustomScrollView(
                                          controller: _scroll,
                                          slivers: [
                                            SliverPadding(
                                              padding: EdgeInsets.fromLTRB(
                                                side,
                                                header + 10,
                                                side,
                                                bottom + 94,
                                              ),
                                              sliver: owner._buildContent(
                                                box.maxWidth -
                                                    2 * (side + _paper.margin),
                                                reader: _paper,
                                                readingContext: context,
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ),
                        ),
                        _ReaderKeepAlive(
                          child: Padding(
                            padding: EdgeInsets.only(
                              top: header,
                              bottom: bottom + 58,
                            ),
                            child: Column(
                              children: [
                                DesktopReplyToolbar(
                                  controller: _controller,
                                  mobile: true,
                                ),
                                Expanded(
                                  child: owner.observeReplyScroll(
                                    refreshIndicator(
                                      onRefresh: _controller.onRefresh,
                                      child: CustomScrollView(
                                        controller:
                                            _controller.scrollController,
                                        physics:
                                            const AlwaysScrollableScrollPhysics(),
                                        slivers: [
                                          Obx(
                                            () => owner.replyList(
                                              _controller.loadingState.value,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  }),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: _bar(
                    GlassSurface(
                      level: GlassLevel.light,
                      color: colors.surface,
                      radius: 0,
                      child: SafeArea(
                        bottom: false,
                        child: SizedBox(
                          height: 56,
                          child: Row(
                            children: [
                              const BackButton(),
                              const SizedBox(width: 12),
                              Expanded(
                                child: MobileRelationTabs(
                                  controller: _tabs,
                                  firstLabel: l.readerBody,
                                  secondLabel: l.feedComment,
                                ),
                              ),
                              TextButton(
                                onPressed: _options,
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(42, 44),
                                  padding: EdgeInsets.zero,
                                ),
                                child: const Text(
                                  'Aa',
                                  style: TextStyle(fontSize: 18),
                                ),
                              ),
                              Obx(
                                () => _controller.isLoaded.value
                                    ? owner._actions()
                                    : const SizedBox(width: 44),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: keyboard,
                  child: _bar(
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: max(
                          0.0,
                          MediaQuery.sizeOf(context).height - keyboard - header,
                        ),
                      ),
                      child: SingleChildScrollView(
                        primary: false,
                        reverse: true,
                        child: ColoredBox(
                          color: colors.surface.withValues(alpha: .96),
                          child: owner.desktopReplyComposer(
                            mobile: true,
                            mobileActions: _controller.showDynActionBar
                                ? _actions()
                                : null,
                          ),
                        ),
                      ),
                    ),
                    bottom: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: _paper.theme(Theme.of(context)),
    child: Builder(builder: _page),
  );
}

class _ReaderKeepAlive extends StatefulWidget {
  const _ReaderKeepAlive({required this.child});
  final Widget child;
  @override
  State<_ReaderKeepAlive> createState() => _ReaderKeepAliveState();
}

class _ReaderKeepAliveState extends State<_ReaderKeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
