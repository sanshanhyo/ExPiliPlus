import 'package:ex_piliplus/router/mobile_page_route.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  tearDown(Get.reset);
  for (final shared in [false, true]) {
    testWidgets(
      'mobile route handles swipe cancel and return (shared: $shared)',
      (tester) async {
        Get.rootController.defaultTransition = Transition.native;
        final key = GlobalKey<NavigatorState>();
        MobilePageRoute<void> route(String name) => MobilePageRoute.from(
          GetPageRoute<void>(
            settings: RouteSettings(
              name: name,
              arguments: shared && name != '/'
                  ? {'coverFlight': Object()}
                  : null,
            ),
            page: () => Scaffold(body: Text(name)),
          ),
        );
        final root = route('/');
        await tester.pumpWidget(
          MaterialApp(navigatorKey: key, onGenerateRoute: (_) => root),
        );
        await tester.pumpAndSettle();
        final second = route('/video');
        key.currentState!.push(second);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          root.secondaryAnimation!.value,
          shared ? isZero : greaterThan(0),
        );
        await tester.pumpAndSettle();
        final drag = await tester.startGesture(const Offset(1, 200));
        await drag.moveBy(const Offset(40, 0));
        await drag.moveBy(const Offset(100, 0));
        await tester.pump();
        expect(second.animation!.value, inExclusiveRange(0, 1));
        await tester.pump(const Duration(milliseconds: 300));
        await drag.up();
        await tester.pumpAndSettle();
        expect(second.isCurrent, isTrue);
        await tester.flingFrom(
          const Offset(1, 200),
          const Offset(600, 0),
          1200,
        );
        await tester.pumpAndSettle();
        expect(root.isCurrent, isTrue);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
