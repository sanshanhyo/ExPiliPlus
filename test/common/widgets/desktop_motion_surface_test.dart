import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _surface = ValueKey('surface');

Widget _host({bool reduceMotion = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: reduceMotion),
  child: const Center(
    child: DesktopMotionEntrance(
      alignment: Alignment.topRight,
      child: SizedBox(key: _surface, width: 160, height: 64),
    ),
  ),
);

double _opacity(WidgetTester tester) => tester
    .widget<FadeTransition>(
      find.ancestor(
        of: find.byKey(_surface),
        matching: find.byType(FadeTransition),
      ),
    )
    .opacity
    .value;

void main() {
  testWidgets('an inserted surface follows the shared entrance', (
    tester,
  ) async {
    await tester.pumpWidget(_host());
    expect(_opacity(tester), 0);

    await tester.pump(DesktopMotion.enter ~/ 2);
    expect(_opacity(tester), closeTo(DesktopMotion.curve.transform(.5), .001));

    await tester.pump(DesktopMotion.enter);
    expect(_opacity(tester), 1);
    expect(tester.getSize(find.byKey(_surface)), const Size(160, 64));
  });

  testWidgets('reducing motion immediately settles the visible surface', (
    tester,
  ) async {
    await tester.pumpWidget(_host());
    await tester.pump(DesktopMotion.enter ~/ 4);
    expect(_opacity(tester), lessThan(1));

    await tester.pumpWidget(_host(reduceMotion: true));
    expect(_opacity(tester), 1);
    expect(
      desktopPopupAnimationStyle(tester.element(find.byKey(_surface))),
      AnimationStyle.noAnimation,
    );
  });
}
