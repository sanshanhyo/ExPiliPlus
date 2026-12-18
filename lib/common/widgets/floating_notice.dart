import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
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
  });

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
      padding: EdgeInsets.all(onTap == null ? 16 : 12),
      child: Row(
        crossAxisAlignment: onTap == null
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          Icon(icon, color: iconColor ?? theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: title == null && actions.isEmpty
                ? buildMessage(theme.textTheme.bodyMedium)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title case final heading?) ...[
                        Text(heading, style: theme.textTheme.titleSmall),
                        const SizedBox(height: 4),
                      ],
                      buildMessage(theme.textTheme.bodySmall),
                      if (actions.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Wrap(spacing: 4, children: actions),
                      ],
                    ],
                  ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded, size: 18),
          ],
        ],
      ),
    );
    final notice = Semantics(
      liveRegion: true,
      button: onTap != null,
      child: Material(
        elevation: 8,
        borderRadius: radius,
        color: theme.colorScheme.surfaceContainerHigh,
        child: onTap == null
            ? content
            : InkWell(borderRadius: radius, onTap: onTap, child: content),
      ),
    );
    return PlatformUtils.isDesktop
        ? DesktopMotionEntrance(
            alignment: Alignment.topRight,
            offset: const Offset(0, -5),
            child: notice,
          )
        : notice;
  }
}
