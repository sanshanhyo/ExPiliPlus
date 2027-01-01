import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:yuri/utils/platform_utils.dart';

/// Watch only the comment viewport. The editor has its own scrolling content.
mixin ReplyComposerVisibility<T extends StatefulWidget> on State<T> {
  final _scrollingReplies = ValueNotifier(false);
  Timer? _restoreComposer;
  FocusNode? _composerFocus;
  double _travel = 0;

  @protected
  bool get mobileComposerScroll => PlatformUtils.isMobile;

  void _revealComposer() {
    _travel = 0;
    _scrollingReplies.value = false;
  }

  void _focusChanged() {
    if (_composerFocus?.hasFocus ?? false) _revealComposer();
  }

  void _mobileScroll(ScrollNotification event) {
    final metrics = event.metrics;
    if (metrics.pixels <= metrics.minScrollExtent) {
      _revealComposer();
      return;
    }
    if (event is ScrollStartNotification || event is ScrollEndNotification) {
      _travel = 0;
      return;
    }
    // Count only in-range finger motion, never a fling or elastic rebound.
    if (event is! ScrollUpdateNotification ||
        event.dragDetails == null ||
        (_composerFocus?.hasFocus ?? false)) {
      return;
    }
    final delta = event.scrollDelta ?? 0;
    final min = metrics.minScrollExtent;
    final max = metrics.maxScrollExtent;
    final movement =
        metrics.pixels.clamp(min, max) -
        (metrics.pixels - delta).clamp(min, max);
    final hidden = _scrollingReplies.value;
    final threshold = hidden ? 48.0 : 20.0;
    _travel = (_travel + (hidden ? -movement : movement))
        .clamp(0.0, threshold)
        .toDouble();
    if (_travel >= threshold) {
      _travel = 0;
      _scrollingReplies.value = !hidden;
    }
  }

  Widget observeReplyScroll(
    Widget child,
  ) => NotificationListener<ScrollNotification>(
    onNotification: (event) {
      if (event.depth != 0 || event.metrics.axis != Axis.vertical) return false;
      if (mobileComposerScroll) {
        _mobileScroll(event);
        return false;
      }
      if (event is ScrollUpdateNotification && (event.scrollDelta ?? 0) != 0) {
        _restoreComposer?.cancel();
        _scrollingReplies.value = true;
      } else if (event is ScrollEndNotification && _scrollingReplies.value) {
        // Wheel notches each generate an end event.
        _restoreComposer?.cancel();
        _restoreComposer = Timer(const Duration(milliseconds: 180), () {
          _scrollingReplies.value = false;
        });
      }
      return false;
    },
    child: child,
  );

  Widget scrollingReplyComposer(FocusNode focus, Widget child) {
    if (mobileComposerScroll && _composerFocus != focus) {
      _composerFocus?.removeListener(_focusChanged);
      _composerFocus = focus..addListener(_focusChanged);
    }
    return ListenableBuilder(
      listenable: Listenable.merge([_scrollingReplies, focus]),
      child: child,
      builder: (context, child) {
        final hidden = _scrollingReplies.value && !focus.hasFocus;
        return TweenAnimationBuilder<double>(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 140),
          tween: Tween(end: hidden ? 0 : 1),
          curve: Curves.easeOut,
          builder: (context, height, child) => ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: height,
              child: child,
            ),
          ),
          child: IgnorePointer(ignoring: hidden, child: child),
        );
      },
    );
  }

  @override
  void dispose() {
    _restoreComposer?.cancel();
    _composerFocus?.removeListener(_focusChanged);
    _scrollingReplies.dispose();
    super.dispose();
  }
}
