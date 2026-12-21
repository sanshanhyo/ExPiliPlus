import 'package:ex_piliplus/pages/main/mobile_page_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('phone switching follows the page and reverses mid-flight', (
    tester,
  ) async {
    final pages = MobilePageController(initialPage: 0);
    addTearDown(pages.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: PageView(
          controller: pages,
          physics: const NeverScrollableScrollPhysics(),
          children: const [Text('home'), Text('feed')],
        ),
      ),
    );
    final forward = pages.select(1, animated: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 65));
    final halfway = pages.progress;
    expect(halfway, inExclusiveRange(0, 1));
    expect(
      tester.getTopLeft(find.text('home')).dx,
      closeTo(-halfway * tester.getSize(find.byType(PageView)).width, .01),
    );
    final reverse = pages.select(0, animated: true);
    expect(pages.progress, halfway);
    await tester.pumpAndSettle();
    await Future.wait([forward, reverse]);
    expect(pages.progress, 0);
    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(pages.progress, 0);
    await pages.select(1, animated: false);
    expect(pages.progress, 1);
    await tester.pump();
    expect(find.text('feed'), findsOneWidget);
  });
}
