import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/models/dynamics/up.dart';
import 'package:yuri/pages/dynamics/widgets/author_wheel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final left in [true, false]) {
    testWidgets('wheel ${left ? 'left' : 'right'} opens, rotates and cancels', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final results = <int>[];
      int count = 5;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          locale: const Locale('en'),
          home: Scaffold(
            body: AuthorWheel(
              data: (_) => (
                authors: List.generate(
                  count,
                  (i) => UpItem(mid: i - 1, uname: 'Item $i'),
                ),
                live: <int>{},
                selected: -1,
              ),
              loadMore: () async {
                count = 80;
              },
              pulse: (_) {},
              select: (author, index) => results.add(index),
              child: ListView.builder(
                itemCount: 50,
                itemBuilder: (_, i) =>
                    SizedBox(height: 72, child: Text('row $i')),
              ),
            ),
          ),
        ),
      );
      Future<TestGesture> open() async {
        final drag = await tester.startGesture(Offset(left ? 8 : 382, 580));
        await drag.moveBy(Offset(left ? 48 : -48, 0));
        await tester.pump();
        expect(find.text('Item 0'), findsOneWidget);
        return drag;
      }

      final backwards = await open();
      expect(find.text('Slide inward to cancel'), findsNothing);
      await backwards.moveBy(const Offset(0, 48));
      await tester.pump();
      expect(find.text('Item 4'), findsOneWidget);
      await backwards.moveBy(const Offset(0, -48));
      await backwards.moveBy(const Offset(0, -48));
      await tester.pump();
      expect(find.text('Item 0'), findsOneWidget);
      await backwards.cancel();
      await tester.pumpAndSettle();
      results.clear();
      count = 2;
      final short = await open();
      await short.moveBy(const Offset(0, 48));
      await tester.pump();
      expect(find.text('Item 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await short.up();
      await tester.pumpAndSettle();
      results.clear();
      count = 5;
      final gesture = await open();
      await gesture.moveBy(const Offset(0, -48));
      await tester.pump();
      expect(find.text('Item 1'), findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(results, [1]);
      final cancel = await open();
      await cancel.moveBy(Offset(left ? 165 : -165, 0));
      await tester.pump();
      expect(find.text('Release to cancel'), findsOneWidget);
      await cancel.up();
      await tester.pumpAndSettle();
      expect(results, [1]);
      final hold = await open();
      await hold.moveBy(const Offset(0, -160));
      await tester.pump();
      for (var i = 0; i < 50; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      await hold.moveBy(const Offset(0, 160));
      await tester.pump();
      final focused = tester
          .widget<Text>(
            find.byWidgetPredicate(
              (w) => w is Text && (w.data?.startsWith('Item ') ?? false),
            ),
          )
          .data!;
      final index = int.parse(focused.split(' ').last);
      expect(index, greaterThan(5));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(focused), findsOneWidget);
      await hold.moveBy(Offset(left ? 165 : -165, 0));
      await tester.pump();
      expect(find.text('Release to cancel'), findsOneWidget);
      await hold.moveBy(Offset(left ? -165 : 165, 0));
      await tester.pump();
      expect(find.text('Release to cancel'), findsNothing);
      await hold.up();
      await tester.pumpAndSettle();
      expect(results, [1, index]);
    });
  }
}
