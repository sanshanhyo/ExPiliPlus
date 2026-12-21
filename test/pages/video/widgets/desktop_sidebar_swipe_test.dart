import 'package:ex_piliplus/pages/video/widgets/desktop_sidebar_swipe.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const hit = Offset(100, 100);
  late List<int> selected;
  setUp(() => selected = []);
  Widget build({int index = 1, VoidCallback? back, Widget? child}) =>
      Directionality(
        textDirection: TextDirection.ltr,
        child: DesktopSidebarSwipe(
          index: index,
          count: 3,
          onSelected: selected.add,
          onBack: back,
          child: child ?? const SizedBox.expand(),
        ),
      );

  Future<void> pan(
    WidgetTester tester,
    List<Offset> points, {
    double scale = 1,
  }) async {
    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.trackpad,
    );
    await gesture.panZoomStart(hit);
    for (final delta in points) {
      await gesture.panZoomUpdate(hit, pan: delta, scale: scale);
    }
    await gesture.panZoomEnd();
    await tester.pump();
  }

  testWidgets('one horizontal trackpad swipe selects one adjacent panel', (
    tester,
  ) async {
    await tester.pumpWidget(build());
    await pan(tester, [const Offset(-50, 3), const Offset(-300, 5)]);
    await pan(tester, [const Offset(60, 2)]);
    expect(selected, [2, 0]);
    await tester.pumpWidget(build(index: 0));
    await pan(tester, [const Offset(60, 2)]);
    expect(selected, [2, 0]);
  });

  testWidgets(
    'vertical scrolling, mouse drags, pinch and jitter do not switch',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        build(
          child: ListView.builder(
            controller: controller,
            itemCount: 100,
            itemBuilder: (_, _) => const SizedBox(height: 50),
          ),
        ),
      );
      await pan(tester, [const Offset(0, -40), const Offset(0, -120)]);
      expect(controller.offset, greaterThan(0));
      await pan(tester, [const Offset(4, -30), const Offset(100, -34)]);
      await pan(tester, [const Offset(55, 0)], scale: 1.2);
      await pan(tester, [const Offset(18, 0)]);
      await tester.dragFrom(
        hit,
        const Offset(120, 0),
        kind: PointerDeviceKind.mouse,
      );
      expect(selected, isEmpty);
    },
  );

  testWidgets('horizontal wheel burst and inertia advance only once', (
    tester,
  ) async {
    await tester.pumpWidget(build());
    Future<void> wheel(double dx) => tester.sendEventToBinding(
      PointerScrollEvent(
        position: hit,
        scrollDelta: Offset(dx, 0),
      ),
    );
    await wheel(20);
    await wheel(28);
    await wheel(70);
    expect(selected, [2]);
    await tester.pump(const Duration(milliseconds: 250));
    await wheel(-65);
    await tester.pump(const Duration(milliseconds: 250));
    expect(selected, [2, 0]);
  });

  testWidgets('nested replies swipe back without skipping the comment list', (
    tester,
  ) async {
    var pops = 0;
    await tester.pumpWidget(build(back: () => pops++));
    await pan(tester, [const Offset(60, 0), const Offset(160, 0)]);
    await pan(tester, [const Offset(-70, 0)]);
    expect(pops, 1);
    expect(selected, isEmpty);
  });

  Widget pages(int index, {bool reduced = false}) => MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: DesktopSidebarPages(
        index: index,
        pages: const [
          SizedBox.expand(key: ValueKey('left')),
          SizedBox.expand(key: ValueKey('right')),
        ],
      ),
    ),
  );

  testWidgets('mounted tabs slide in both directions and preserve state', (
    tester,
  ) async {
    await tester.pumpWidget(pages(0));
    final left = find.byType(SizedBox).first;
    final oldElement = tester.element(left);
    await tester.pumpWidget(pages(1));
    await tester.pump(const Duration(milliseconds: 90));
    expect(tester.getTopLeft(left).dx, lessThan(0));
    expect(
      tester.getTopLeft(find.byType(SizedBox).last).dx,
      inExclusiveRange(0, 800),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SizedBox), findsOneWidget);
    await tester.pumpWidget(pages(0));
    await tester.pump(const Duration(milliseconds: 90));
    expect(tester.getTopLeft(left).dx, lessThan(0));
    expect(tester.getTopLeft(find.byType(SizedBox).last).dx, greaterThan(0));
    await tester.pumpAndSettle();
    expect(tester.element(left), same(oldElement));
  });

  testWidgets('reduced motion immediately hides departing sidebar', (
    tester,
  ) async {
    await tester.pumpWidget(pages(0, reduced: true));
    await tester.pumpWidget(pages(1, reduced: true));
    expect(find.byType(SizedBox), findsOneWidget);
    expect(tester.getTopLeft(find.byType(SizedBox)).dx, 0);
  });
}
