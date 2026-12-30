import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Watch only the comment viewport. The editor has its own scrolling content.
mixin ReplyComposerVisibility<T extends StatefulWidget> on State<T> {
  final _scrollingReplies = ValueNotifier(false);
  Timer? _restoreComposer;

  Widget observeReplyScroll(
    Widget child,
  ) => NotificationListener<ScrollNotification>(
    onNotification: (event) {
      if (event.depth != 0 || event.metrics.axis != Axis.vertical) return false;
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

  Widget scrollingReplyComposer(FocusNode focus, Widget child) =>
      ListenableBuilder(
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

  @override
  void dispose() {
    _restoreComposer?.cancel();
    _scrollingReplies.dispose();
    super.dispose();
  }
}
