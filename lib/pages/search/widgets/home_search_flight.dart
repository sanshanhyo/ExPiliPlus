import 'package:ex_piliplus/router/mobile_page_route.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

/// Only searches opened from a visible home field share its geometry.
final class HomeSearchFlight implements SharedElementFlight {
  Widget wrap(Widget child, {required String hint}) => Hero(
    tag: this,
    transitionOnUserGestures: true,
    createRectTween: (begin, end) => RectTween(begin: begin, end: end),
    // Keep the actual editor mounted so keyboard focus survives the flight.
    placeholderBuilder: (_, size, child) => SizedBox.fromSize(
      size: size,
      child: Visibility(
        visible: false,
        maintainState: true,
        maintainAnimation: true,
        maintainSize: true,
        maintainFocusability: true,
        child: child,
      ),
    ),
    flightShuttleBuilder: (context, animation, direction, from, to) {
      final colors = Theme.of(context).colorScheme;
      return Material(
        shape: const StadiumBorder(),
        color: Color.alphaBlend(
          colors.onSurface.withValues(alpha: .065),
          colors.surface,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              hint,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: colors.outline),
            ),
          ),
        ),
      );
    },
    child: child,
  );
}

/// The focus request travels independently of the optional shared element.
class HomeSearchTrigger extends StatelessWidget {
  const HomeSearchTrigger({
    super.key,
    required this.child,
    required this.onOpen,
    required this.borderRadius,
    required this.splashColor,
  });

  final Widget child;
  final ValueChanged<bool> onOpen;
  final BorderRadius borderRadius;
  final Color splashColor;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: borderRadius,
    splashColor: splashColor,
    onTap: () => onOpen(Pref.homeSearchAutoFocus),
    onLongPress: () => onOpen(true),
    child: child,
  );
}
