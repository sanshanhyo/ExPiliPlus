import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/common/widgets/glass_surface.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

/// Rounded notice shared by prediction results and desktop status updates.
class FloatingNotice extends StatelessWidget {
  const FloatingNotice({
    super.key,
    required this.icon,
    required this.message,
    this.title,
    this.actions = const [],
    this.iconColor,
    this.onTap,
    this.messageBuilder,
    this.reserveCloseButton = false,
  });

  final bool reserveCloseButton;
  final IconData icon;
  final String message;
  final String? title;
  final List<Widget> actions;
  final Color? iconColor;
  final VoidCallback? onTap;
  final Widget Function(BuildContext context, String text, TextStyle? style)?
  messageBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget buildMessage(TextStyle? style) =>
        messageBuilder?.call(context, message, style) ??
        Text(message, style: style);

    final radius = BorderRadius.circular(14);
    final content = Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        onTap == null || reserveCloseButton ? 40 : 12,
        16,
      ),
      child: Row(
        crossAxisAlignment: onTap == null
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          Icon(icon, color: iconColor ?? theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: title == null && actions.isEmpty
                ? buildMessage(
                    theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title case final heading?) ...[
                        Text(
                          heading,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 4),
                      ],
                      buildMessage(
                        theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      if (actions.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Wrap(spacing: 4, children: actions),
                      ],
                    ],
                  ),
          ),
          if (onTap != null && !reserveCloseButton) ...[
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded, size: 18),
          ],
        ],
      ),
    );
    return Semantics(
      liveRegion: true,
      button: onTap != null,
      child: GlassSurface(
        radius: 18,
        level: GlassLevel.heavy,
        protectContrast: true,
        child: Material(
          type: MaterialType.transparency,
          child: onTap == null
              ? content
              : InkWell(borderRadius: radius, onTap: onTap, child: content),
        ),
      ),
    );
  }
}

/// A single, non-modal overlay per navigator. Independent cards can expire,
/// pause, or be replaced without removing another feature's notification.
class NoticeChannel {
  static final _hosts = Expando<_NoticeHost>();
  static final _topHosts = Expando<_NoticeHost>();
  _NoticeHost? _host;
  void hide() {
    final host = _host;
    _host = null;
    host?.remove(this);
  }

  void show(
    OverlayState overlay, {
    required FloatingNotice notice,
    Duration duration = const Duration(seconds: 6),
    String? closeLabel,
    bool topRight = false,
  }) {
    hide();
    if (!overlay.mounted) return;
    final upper = topRight && PlatformUtils.isDesktop;
    final hosts = upper ? _topHosts : _hosts;
    final host = hosts[overlay] ??= _NoticeHost(overlay, upper);
    _host = host;
    final key = UniqueKey();
    host.add(
      this,
      _CountdownCard(
        key: key,
        duration: duration,
        onClose: () {
          // An old card can tick once before the replacement overlay builds.
          if (host.cards[this]?.key == key) hide();
        },
        notice: notice,
        closeLabel: closeLabel,
      ),
    );
  }
}

class _NoticeHost {
  _NoticeHost(this.overlay, this.topRight);
  final bool topRight;
  final OverlayState overlay;
  OverlayEntry? entry;
  final cards = <NoticeChannel, Widget>{};

  void add(NoticeChannel channel, Widget card) {
    if (cards.length >= 3) cards.keys.first.hide();
    cards[channel] = card;
    if (entry == null) {
      overlay.insert(entry = OverlayEntry(builder: _build));
    } else {
      entry!.markNeedsBuild();
    }
  }

  void remove(NoticeChannel channel) {
    cards.remove(channel);
    if (cards.isEmpty) {
      if (overlay.mounted) entry?.remove();
      entry?.dispose();
      entry = null;
    } else if (overlay.mounted) {
      entry?.markNeedsBuild();
    }
  }

  Widget _build(BuildContext context) {
    final desktop = PlatformUtils.isDesktop;
    return Positioned.fill(
      child: SafeArea(
        minimum: const EdgeInsets.all(16),
        child: Align(
          alignment: topRight
              ? Alignment.topRight
              : desktop
              ? Alignment.bottomRight
              : Alignment.topCenter,
          child: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              reverse: desktop && !topRight,
              primary: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 10,
                children: desktop
                    ? cards.values.toList()
                    : cards.values.toList().reversed.toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CountdownCard extends StatefulWidget {
  const _CountdownCard({
    super.key,
    required this.duration,
    required this.onClose,
    required this.notice,
    this.closeLabel,
  });
  final Duration duration;
  final VoidCallback onClose;
  final FloatingNotice notice;
  final String? closeLabel;
  @override
  State<_CountdownCard> createState() => _CountdownCardState();
}

class _CountdownCardState extends State<_CountdownCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController clock;
  bool hover = false, pressed = false;
  @override
  void initState() {
    super.initState();
    clock =
        AnimationController(
            vsync: this,
            duration: widget.duration,
            animationBehavior: AnimationBehavior.preserve,
          )
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed) widget.onClose();
          })
          ..forward();
  }

  void _sync() {
    if (hover || pressed) {
      clock.stop();
    } else if (!clock.isAnimating) {
      clock.forward();
    }
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return Dismissible(
      key: ObjectKey(widget.notice),
      onDismissed: (_) => widget.onClose(),
      direction: PlatformUtils.isMobile && widget.notice.reserveCloseButton
          ? DismissDirection.up
          : DismissDirection.horizontal,
      resizeDuration: null,
      child: MouseRegion(
        onEnter: (_) {
          hover = true;
          _sync();
        },
        onExit: (_) {
          hover = false;
          _sync();
        },
        child: Listener(
          onPointerDown: (_) {
            pressed = true;
            _sync();
          },
          onPointerUp: (_) {
            pressed = false;
            _sync();
          },
          onPointerCancel: (_) {
            pressed = false;
            _sync();
          },
          child: Stack(
            children: [
              widget.notice,
              Positioned(
                top: 3,
                right: 3,
                child: Material(
                  type: MaterialType.transparency,
                  child: IconButton(
                    tooltip:
                        widget.closeLabel ??
                        MaterialLocalizations.of(context).closeButtonTooltip,
                    icon: Icon(
                      Icons.close_rounded,
                      size: 17,
                      color: colors.onSurfaceVariant,
                    ),
                    onPressed: widget.onClose,
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 36,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 0,
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: const Size(double.infinity, 2.5),
                    painter: GlassProgressPaint(
                      ReverseAnimation(clock),
                      widget.notice.iconColor ?? colors.primary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
