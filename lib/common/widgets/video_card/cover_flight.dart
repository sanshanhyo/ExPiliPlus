import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:get/get.dart' show Get, GetNavigation, Transition;
import 'package:material_ui/material_ui.dart';

/// Identity is tied to a mounted card, not a video ID. Recommendations may
/// contain the same video twice, or recycle a list element for a new cover.
class CoverFlight {
  CoverFlight._(this._url);

  final String _url;
  static final _tags = Expando<CoverFlight>();

  static CoverFlight? forCard(BuildContext context, String? cover) {
    if (!PlatformUtils.isMobile ||
        cover == null ||
        cover.trim().isEmpty ||
        MediaQuery.disableAnimationsOf(context) ||
        Get.defaultTransition != Transition.native) {
      return null;
    }
    return identityFor(context, cover);
  }

  @visibleForTesting
  static CoverFlight identityFor(BuildContext context, String cover) {
    final previous = _tags[context];
    if (previous != null && previous._url == cover) return previous;
    return _tags[context] = CoverFlight._(cover);
  }

  Widget thumbnail(Widget child) => Hero(
    tag: this,
    transitionOnUserGestures: true,
    child: child,
  );

  // Fly the card image in the overlay. Never reparent or hide the native
  // player, which must keep preparing frames during the route transition.
  Widget get playerAnchor => Positioned.fill(
    child: IgnorePointer(
      child: Hero(
        tag: this,
        transitionOnUserGestures: true,
        createRectTween: (begin, end) => RectTween(begin: begin, end: end),
        flightShuttleBuilder: (_, animation, direction, from, to) {
          final source = direction == HeroFlightDirection.push ? from : to;
          final child = (source.widget as Hero).child;
          return AnimatedBuilder(
            animation: animation,
            child: FittedBox(
              fit: BoxFit.cover,
              child: child,
            ),
            builder: (_, image) => ClipRRect(
              borderRadius: BorderRadius.circular(10 * (1 - animation.value)),
              child: Opacity(
                opacity: 1 - const Interval(.8, 1).transform(animation.value),
                child: image,
              ),
            ),
          );
        },
        child: const SizedBox.expand(),
      ),
    ),
  );
}
