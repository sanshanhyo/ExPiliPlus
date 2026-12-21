import 'dart:io';

import 'package:ex_piliplus/common/widgets/scroll_behavior.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  if (!(Platform.isMacOS || Platform.isLinux || Platform.isWindows)) return;

  Widget app(Widget child) => MaterialApp(
    scrollBehavior: const CustomScrollBehavior(),
    home: Scaffold(body: child),
  );

  testWidgets(
    'wheel and trackpad scroll vertical lists with one passive thumb',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        app(
          ListView.builder(
            controller: controller,
            itemCount: 100,
            itemExtent: 50,
            itemBuilder: (_, i) => Text('item $i'),
          ),
        ),
      );
      expect(
        tester.widget<RawScrollbar>(find.byType(RawScrollbar)).interactive,
        false,
      );
      final point = tester.getCenter(find.byType(ListView));
      await tester.sendEventToBinding(
        PointerScrollEvent(position: point, scrollDelta: const Offset(0, 80)),
      );
      await tester.pump();
      expect(controller.offset, 80);
      final trackpad = await tester.createGesture(
        kind: PointerDeviceKind.trackpad,
      );
      await trackpad.panZoomStart(point);
      await trackpad.panZoomUpdate(point, pan: const Offset(0, -80));
      await trackpad.panZoomUpdate(point, pan: const Offset(0, -160));
      await trackpad.panZoomEnd();
      await tester.pumpAndSettle();
      expect(controller.offset, greaterThan(80));
    },
  );

  testWidgets('horizontal lists keep shift-wheel without a vertical thumb', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      app(
        ListView(
          controller: controller,
          scrollDirection: Axis.horizontal,
          children: const [SizedBox(width: 2400)],
        ),
      ),
    );
    expect(find.byType(RawScrollbar), findsNothing);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(find.byType(ListView)),
        scrollDelta: const Offset(0, 60),
      ),
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(controller.offset, 60);
  });

  testWidgets(
    'explicit scrollbars and locked lists do not receive another thumb',
    (tester) async {
      await tester.pumpWidget(app(Scrollbar(child: ListView())));
      expect(find.byType(RawScrollbar), findsNothing);
      await tester.pumpWidget(
        app(ListView(physics: const NeverScrollableScrollPhysics())),
      );
      expect(find.byType(RawScrollbar), findsNothing);
    },
  );

  testWidgets(
    'shared primary positions stay independent without controller assertions',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      Widget list() => Expanded(
        child: ListView.builder(
          primary: true,
          itemCount: 100,
          itemExtent: 48,
          itemBuilder: (_, i) => Text('row $i'),
        ),
      );
      await tester.pumpWidget(
        app(
          PrimaryScrollController(
            controller: controller,
            child: Row(children: [list(), list()]),
          ),
        ),
      );
      expect(controller.positions.length, 2);
      expect(find.byType(RawScrollbar), findsNWidgets(2));
      await tester.drag(find.byType(ListView).first, const Offset(0, -140));
      await tester.pumpAndSettle();
      expect(controller.positions.first.pixels, greaterThan(0));
      expect(controller.positions.last.pixels, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('nested tab lists keep one thumb per visible scroll region', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        DefaultTabController(
          length: 2,
          child: NestedScrollView(
            headerSliverBuilder: (_, _) => const [
              SliverToBoxAdapter(child: SizedBox(height: 80)),
            ],
            body: TabBarView(
              children: [
                for (var j = 0; j < 2; j++)
                  ListView.builder(
                    key: PageStorageKey(j),
                    itemCount: 100,
                    itemExtent: 48,
                    itemBuilder: (_, i) => Text('tab $j row $i'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      if (i == 1) {
        await tester.drag(find.byType(TabBarView), const Offset(-700, 0));
        await tester.pumpAndSettle();
      }
      expect(find.byType(RawScrollbar), findsOneWidget);
      await tester.drag(find.byKey(PageStorageKey(i)), const Offset(0, -230));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
