import 'package:material_ui/material_ui.dart';
import 'package:yuri/utils/platform_utils.dart';

/// The compact back control shared by the desktop feed and settings.
class DesktopBackButton extends StatelessWidget {
  const DesktopBackButton({
    super.key,
    required this.onPressed,
    this.tooltip,
  });

  final VoidCallback? onPressed;
  final String? tooltip;

  /// Leave mobile and dialog leading controls to their native app bars.
  static Widget? leading(BuildContext context) {
    if (!PlatformUtils.isDesktop) return null;
    final route = ModalRoute.of(context);
    if (route == null ||
        !route.impliesAppBarDismissal ||
        route is PageRoute && route.fullscreenDialog) {
      return null;
    }
    return Center(
      child: DesktopBackButton(onPressed: () => Navigator.maybePop(context)),
    );
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 32,
    height: 36,
    child: IconButton(
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      tooltip: tooltip ?? MaterialLocalizations.of(context).backButtonTooltip,
      onPressed: onPressed,
      icon: const Icon(Icons.chevron_left, size: 20),
    ),
  );
}
