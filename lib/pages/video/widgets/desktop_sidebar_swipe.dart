import 'dart:async';

import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Trackpad pans move the content. Scroll signals move the viewport instead.
class DesktopSidebarSwipe extends StatefulWidget {
  const DesktopSidebarSwipe({
    super.key,
    required this.child,
    required this.index,
    required this.count,
    required this.onSelected,
    this.onBack,
  });

  final Widget child;
  final int index;
  final int count;
  final ValueChanged<int> onSelected;
  final VoidCallback? onBack;

  @override
  State<DesktopSidebarSwipe> createState() => _DesktopSidebarSwipeState();
}

class _DesktopSidebarSwipeState extends State<DesktopSidebarSwipe> {
  Timer? _wheelEnd;
  Offset _wheel = Offset.zero;
  bool _consumed = false;
  int? _pan;

  void _update(Offset displacement) {
    if (_consumed || displacement.distanceSquared < 12 * 12) return;
    final x = displacement.dx;
    if (x.abs() < displacement.dy.abs() * 1.6) {
      _consumed = true; // A vertical scroll must never change tabs later.
      return;
    }
    if (x.abs() < 42) return;
    _consumed = true;
    if (widget.index < 0) return;
    final forward =
        (x < 0) == (Directionality.of(context) == TextDirection.ltr);
    if (widget.onBack case final back?) {
      if (!forward) back();
      return;
    }
    final next = widget.index + (forward ? 1 : -1);
    if (next >= 0 && next < widget.count) widget.onSelected(next);
  }

  void _signal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || _pan != null) return;
    if (_wheelEnd == null) {
      _wheel = Offset.zero;
      _consumed = false;
    }
    _wheelEnd?.cancel();
    _wheelEnd = Timer(
      const Duration(milliseconds: 200),
      () => _wheelEnd = null,
    );
    _wheel -= event.scrollDelta;
    if (_wheel.dx.abs() <= _wheel.dy.abs()) {
      if (_wheel.dy.abs() >= 12) _consumed = true;
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (_) {
        if (mounted) _update(_wheel);
      },
    );
  }

  @override
  void dispose() {
    _wheelEnd?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerSignal: _signal,
    onPointerPanZoomStart: (event) {
      _wheelEnd?.cancel();
      _wheelEnd = null;
      _pan = event.pointer;
      _consumed = false;
    },
    onPointerPanZoomUpdate: (event) {
      if (_pan != event.pointer) return;
      if (event.scale != 1 || event.rotation != 0) _consumed = true;
      _update(event.pan);
    },
    onPointerPanZoomEnd: (event) {
      if (_pan == event.pointer) _pan = null;
    },
    child: widget.child,
  );
}

/// Keep visited tabs mounted while sliding only the two involved in the
/// transition. Neither focus nor pointer events may reach the departing tab.
class DesktopSidebarPages extends StatefulWidget {
  const DesktopSidebarPages({
    super.key,
    required this.index,
    required this.pages,
  });

  final int index;
  final List<Widget> pages;

  @override
  State<DesktopSidebarPages> createState() => _DesktopSidebarPagesState();
}

class _DesktopSidebarPagesState extends State<DesktopSidebarPages>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    value: 1,
    duration: DesktopMotion.enter,
  );
  int? _outgoing;
  double _direction = 1;
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = DesktopMotion.reduced(context);
    if (_reduced && _motion.isAnimating) _motion.value = 1;
  }

  @override
  void didUpdateWidget(DesktopSidebarPages oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.index;
    if (previous == widget.index &&
        oldWidget.pages.length == widget.pages.length) {
      return;
    }
    if (_reduced ||
        previous < 0 ||
        widget.index < 0 ||
        oldWidget.pages.length != widget.pages.length ||
        oldWidget.pages[previous].key != widget.pages[previous].key) {
      _outgoing = null;
      _motion.value = 1;
      return;
    }
    _outgoing = previous;
    _direction = widget.index > previous ? 1 : -1;
    _motion.forward(from: 0);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context) == TextDirection.ltr
        ? _direction
        : -_direction;
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (final (i, page) in widget.pages.indexed)
            AnimatedBuilder(
              key: page.key ?? ValueKey(i),
              animation: _motion,
              child: IgnorePointer(
                ignoring: i != widget.index,
                child: ExcludeSemantics(
                  excluding: i != widget.index,
                  child: ExcludeFocus(
                    excluding: i != widget.index,
                    child: page,
                  ),
                ),
              ),
              builder: (context, child) {
                final active = i == widget.index;
                final visible =
                    active || (i == _outgoing && !_motion.isCompleted);
                final progress = DesktopMotion.curve.transform(_motion.value);
                return Offstage(
                  offstage: !visible,
                  child: TickerMode(
                    enabled: active,
                    child: FractionalTranslation(
                      translation: Offset(
                        visible ? direction * ((active ? 1 : 0) - progress) : 0,
                        0,
                      ),
                      child: child,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
