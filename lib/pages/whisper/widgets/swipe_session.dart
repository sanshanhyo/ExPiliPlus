import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/utils/feed_back.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

typedef SessionAction = ({
  String label,
  IconData icon,
  Color color,
  VoidCallback invoke,
});

class _InboxDrag extends HorizontalDragGestureRecognizer {
  double edge = 24;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      event.position.dx >= edge && super.isPointerAllowed(event);
}

/// Swiping only reveals actions. In particular, a full swipe never deletes.
class SwipeSession extends StatefulWidget {
  const SwipeSession({
    super.key,
    required this.child,
    required this.trailing,
    this.read,
    this.pulse = feedBack,
  });
  final Widget child;
  final SessionAction? read;
  final List<SessionAction> trailing;
  final VoidCallback pulse;

  @override
  State<SwipeSession> createState() => _SwipeSessionState();
}

class _SwipeSessionState extends State<SwipeSession>
    with SingleTickerProviderStateMixin {
  late final _slide = AnimationController.unbounded(vsync: this);
  static const _cell = 68.0;
  bool _armed = false;

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(SwipeSession oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trailing.length != widget.trailing.length ||
        (widget.read == null && _slide.value > 0)) {
      _slide.value = 0;
    }
  }

  double get _right => widget.read == null ? 0 : _cell;
  double get _left => -(_cell * widget.trailing.length);

  void _move(DragUpdateDetails details) {
    final x = (_slide.value + details.delta.dx).clamp(_left, _right);
    final armed = x.abs() >= 40;
    if (!_armed && armed) widget.pulse();
    _armed = armed;
    _slide.value = x;
  }

  void _settle(double x) {
    if (_slide.value == x) return;
    final duration = VisualEffects.read(context).duration(180);
    if (duration == Duration.zero) {
      _slide.value = x;
    } else {
      _slide.animateTo(x, duration: duration, curve: Curves.easeOutCubic);
    }
  }

  void _release(DragEndDetails details) {
    final x = _slide.value;
    final v = details.primaryVelocity ?? 0;
    final open = v.abs() > 450 ? v * x > 0 : _armed;
    _settle(open ? (x > 0 ? _right : _left) : 0);
  }

  Widget _action(SessionAction action) => SizedBox(
    width: _cell,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
      child: Material(
        color: action.color,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            _settle(0);
            action.invoke();
          },
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(action.icon, size: 21, color: Colors.white),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    action.label,
                    maxLines: 1,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final edge = 24 + MediaQuery.viewPaddingOf(context).left;
    return RawGestureDetector(
      gestures: {
        _InboxDrag: GestureRecognizerFactoryWithHandlers<_InboxDrag>(
          _InboxDrag.new,
          (drag) => drag
            ..edge = edge
            ..dragStartBehavior = DragStartBehavior.down
            ..onStart = (_) {
              _slide.stop();
              _armed = _slide.value.abs() >= 40;
            }
            ..onUpdate = _move
            ..onEnd = _release
            ..onCancel = () => _settle(0),
        ),
      },
      child: AnimatedBuilder(
        animation: _slide,
        child: widget.child,
        builder: (context, child) {
          final dx = _slide.value;
          return TapRegion(
            enabled: dx != 0,
            onTapOutside: (_) => _settle(0),
            child: ClipRect(
              child: Stack(
                children: [
                  if (dx != 0)
                    Positioned(
                      top: 0,
                      bottom: 0,
                      left: dx > 0 ? dx - _right : null,
                      right: dx < 0 ? _left - dx : null,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: dx > 0
                            ? [if (widget.read case final read?) _action(read)]
                            : widget.trailing.map(_action).toList(),
                      ),
                    ),
                  Transform.translate(
                    offset: Offset(dx, 0),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: dx == 0 ? null : () => _settle(0),
                      child: IgnorePointer(ignoring: dx != 0, child: child),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
