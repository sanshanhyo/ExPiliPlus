import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/flutter/page/tabs.dart' as pages;
import 'package:flutter/gestures.dart' show HorizontalDragGestureRecognizer;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

Finder _contentFade() => find.descendant(
  of: find.byType(DesktopContentMotion),
  matching: find.byType(FadeTransition),
);

void main() {
  test(
    'desktop routing uses the prediction zoom and honors explicit choices',
    () {
      expect(
        DesktopMotion.pageTransition(Transition.native, reduceMotion: false),
        Transition.zoom,
      );
      expect(
        DesktopMotion.pageTransition(Transition.cupertino, reduceMotion: false),
        Transition.cupertino,
      );
      expect(
        DesktopMotion.pageTransition(
          Transition.noTransition,
          reduceMotion: false,
        ),
        Transition.noTransition,
      );
      expect(
        DesktopMotion.pageTransition(Transition.zoom, reduceMotion: true),
        Transition.noTransition,
      );
    },
  );

  testWidgets('navigation fades and keeps a visited destination scroll state', (
    tester,
  ) async {
    final active = ValueNotifier(0);
    final controller = ScrollController();
    final alternative = ScrollController();
    addTearDown(active.dispose);
    addTearDown(controller.dispose);
    addTearDown(alternative.dispose);

    Widget list(ScrollController scroll, String label) => ListView.builder(
      controller: scroll,
      itemExtent: 40,
      itemCount: 30,
      itemBuilder: (_, index) => Text('$label $index'),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<int>(
          valueListenable: active,
          builder: (_, index, _) => DesktopDestinationView(
            selectedIndex: index,
            children: [list(controller, 'first'), list(alternative, 'second')],
          ),
        ),
      ),
    );
    expect(alternative.hasClients, isFalse);
    controller.jumpTo(280);
    await tester.pump();

    active.value = 1;
    await tester.pump();
    expect(alternative.hasClients, isTrue);
    expect(
      tester.widget<FadeTransition>(_contentFade()).opacity.value,
      lessThan(1),
    );
    expect(find.text('first 7'), findsNothing);
    expect(
      tester
          .widgetList<HeroMode>(find.byType(HeroMode, skipOffstage: false))
          .where((mode) => !mode.enabled),
      hasLength(1),
    );
    await tester.pump(DesktopMotion.enter);
    expect(tester.widget<FadeTransition>(_contentFade()).opacity.value, 1);

    active.value = 0;
    await tester.pumpAndSettle();
    expect(controller.offset, 280);
    expect(find.text('first 7'), findsOneWidget);
    expect(alternative.hasClients, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('reduced motion changes the active content immediately', (
    tester,
  ) async {
    final active = ValueNotifier(0);
    addTearDown(active.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: ValueListenableBuilder<int>(
          valueListenable: active,
          builder: (_, index, _) => DesktopContentMotion(
            revision: index,
            child: Text('Page $index'),
          ),
        ),
      ),
    );
    active.value = 1;
    await tester.pump();
    expect(find.text('Page 1'), findsOneWidget);
    expect(tester.widget<FadeTransition>(_contentFade()).opacity.value, 1);
  });

  testWidgets('immediate tab selection preserves horizontal drag navigation', (
    tester,
  ) async {
    final tabs = TabController(length: 3, vsync: tester);
    addTearDown(tabs.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Column(
            children: [
              TabBar(
                controller: tabs,
                tabs: const [
                  Tab(text: 'A'),
                  Tab(text: 'B'),
                  Tab(text: 'C'),
                ],
              ),
              Expanded(
                child: pages.TabBarView<HorizontalDragGestureRecognizer>(
                  controller: tabs,
                  switchImmediately: true,
                  horizontalDragGestureRecognizer:
                      HorizontalDragGestureRecognizer.new,
                  children: const [
                    Center(child: Text('First page')),
                    Center(child: Text('Second page')),
                    Center(child: Text('Third page')),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('C'));
    await tester.pump();
    expect(find.text('Third page').hitTestable(), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.drag(find.text('Third page'), const Offset(520, 0));
    await tester.pumpAndSettle();
    expect(tabs.index, 1);
    expect(find.text('Second page').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
