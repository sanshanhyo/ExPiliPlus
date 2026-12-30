part of 'package:yuri/pages/live_room/controller.dart';

/// Coalesce bursts without delaying video overlays or allocating another queue.
class LiveChatBatch {
  LiveChatBatch(this.onFlush);

  final VoidCallback onFlush;
  Timer? _pending;

  void schedule() {
    _pending ??= Timer(const Duration(milliseconds: 100), () {
      _pending = null;
      onFlush();
    });
  }

  void cancel() {
    _pending?.cancel();
    _pending = null;
  }
}

mixin _LiveDMMixin
    on GetxController, _LiveDataMixin, _LiveSCMixin, _LiveBlockMixin {
  LiveDmInfoData? dmInfo;
  List<RichTextItem>? savedDanmaku;

  int builtLength = 0;
  final messages = <dynamic>[].obs;
  bool get shouldRefresh => builtLength != messages.length;

  late final _chatBatch = LiveChatBatch(_publishChat);
  final newMessageCount = 0.obs;
  final _backlog = LiveChatBacklog<dynamic>(_kMaxChatCount);

  bool _flushChat() => _backlog.flushTo(
    messages.rawValue,
    following: autoScroll && !disableAutoScroll.value,
    trimAfter: _kTrimCount - _kMaxChatCount,
  );

  bool _scrollScheduled = false;

  // The chat feed may be paused while player danmaku continue independently.
  void _publishChat() {
    if (isClosed || !plPlayerController.showDanmaku) return;
    if (disableAutoScroll.value) {
      newMessageCount.value = _backlog.unread;
    } else if (autoScroll && (_flushChat() || shouldRefresh)) {
      messages.refresh();
      scrollToBottom();
    }
  }

  bool autoScroll = true;
  late final disableAutoScroll = false.obs;
  late final ScrollController scrollController;

  @override
  void onInit() {
    scrollController = ScrollController()..addListener(_scrollListener);
    super.onInit();
  }

  Future<void> prefetchDM() async {
    final res = await LiveHttp.liveRoomDmPrefetch(roomId: roomId);
    if (isClosed) return;
    if (res case Success(:final response)) {
      if (response != null && response.isNotEmpty) {
        final visible = response.where(
          (item) => !isBlocked(item.text, item.extra.mid),
        );
        if (PlatformUtils.isMobile) {
          visible.forEach(_backlog.add);
          refreshMsgIfNeeded();
          return;
        }
        messages.addAll(visible);
        scrollToBottom();
      }
    } else {
      if (kDebugMode) {
        Utils.reportError(res.toString());
      }
    }
  }

  void refreshMsgIfNeeded() {
    if (PlatformUtils.isMobile) {
      _chatBatch.schedule();
    } else if (shouldRefresh) {
      WidgetsBinding.instance.addPostFrameCallback((_) => messages.refresh());
    }
  }

  void scrollToBottom() {
    if (PlatformUtils.isMobile) {
      if (_scrollScheduled) return;
      _scrollScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollScheduled = false;
        if (isClosed ||
            disableAutoScroll.value ||
            !autoScroll ||
            !scrollController.hasClients ||
            scrollController.positions.length != 1) {
          return;
        }
        final pos = scrollController.position;
        if (pos.extentAfter < 1) return;
        if (pos.extentAfter > pos.viewportDimension ||
            WidgetsBinding
                .instance
                .platformDispatcher
                .accessibilityFeatures
                .disableAnimations) {
          _jumpToBottom();
        } else {
          scrollController.animateTo(
            pos.maxScrollExtent,
            duration: const Duration(milliseconds: 95),
            curve: Curves.easeOut,
          );
        }
      });
      return;
    }
    EasyThrottle.throttle(
      'liveDm',
      const Duration(milliseconds: 500),
      () => WidgetsBinding.instance.addPostFrameCallback(_scrollToBottom),
    );
  }

  void _scrollToBottom([_]) {
    if (scrollController.hasClients) {
      scrollController.animateTo(
        scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 500),
        curve: Curves.linearToEaseOut,
      );
    }
  }

  void handleJumpToBottom() {
    if (PlatformUtils.isMobile) {
      _chatBatch.cancel();
      newMessageCount.value = 0;
    }
    disableAutoScroll.value = false;
    if ((PlatformUtils.isMobile && _flushChat()) || shouldRefresh) {
      messages.refresh();
      WidgetsBinding.instance.addPostFrameCallback(_jumpToBottom);
    } else {
      _jumpToBottom();
    }
  }

  void _jumpToBottom([_]) {
    if (scrollController.hasClients) {
      scrollController.jumpTo(scrollController.position.maxScrollExtent);
    }
  }

  void _scrollListener() {
    if (scrollController.positions.length != 1) return;
    final userScrollDirection = scrollController.position.userScrollDirection;
    if (userScrollDirection == .forward) {
      if (!disableAutoScroll.value && PlatformUtils.isMobile) {
        _chatBatch.schedule();
      }
      disableAutoScroll.value = true;
    } else if (userScrollDirection == .reverse) {
      final pos = scrollController.position;
      if (pos.maxScrollExtent - pos.pixels <=
              (PlatformUtils.isMobile ? 16 : 100) &&
          disableAutoScroll.value) {
        if (PlatformUtils.isMobile) newMessageCount.value = 0;
        disableAutoScroll.value = false;
        refreshMsgIfNeeded();
      }
    }
  }

  @override
  void onClose() {
    _chatBatch.cancel();
    _backlog.clear();
    messages.clear();
    savedDanmaku?.clear();
    savedDanmaku = null;
    scrollController
      ..removeListener(_scrollListener)
      ..dispose();
    super.onClose();
  }
}
