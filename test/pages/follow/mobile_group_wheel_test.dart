import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageRoute;
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/models/member/tags.dart';
import 'package:ex_piliplus/models/dynamics/up.dart';
import 'package:get/get.dart';
import 'package:ex_piliplus/pages/follow/widgets/mobile_follow_content.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('group wheel wins only lower edges over page swipe and back', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final selections = <int?>[];
    final nav = GlobalKey<NavigatorState>();
    final pages = PageController();
    addTearDown(pages.dispose);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        localizationsDelegates: appLocalizationsDelegates,
        home: const Scaffold(body: Text('previous')),
      ),
    );
    nav.currentState!.push(
      CupertinoPageRoute<void>(
        builder: (_) => Scaffold(
          body: PageView(
            controller: pages,
            children: [
              FollowGroupWheel(
                enabled: true,
                tags: [
                  MemberTagItemModel(),
                  MemberTagItemModel(tagid: -10, name: 'Stars'),
                  MemberTagItemModel(tagid: 0, name: 'Others'),
                ],
                selected: 0,
                onSelect: selections.add,
                pulse: (_) {},
                child: ListView.builder(
                  itemCount: 30,
                  itemBuilder: (_, i) =>
                      SizedBox(height: 64, child: Text('entry $i')),
                ),
              ),
              const Text('fans'),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final side in [1, -1]) {
      final drag = await tester.startGesture(Offset(side == 1 ? 8 : 382, 540));
      await drag.moveBy(Offset(side * 48, 0));
      await tester.pump();
      await drag.moveBy(const Offset(0, -42));
      await tester.pump();
      expect(find.text('Stars'), findsOneWidget);
      await drag.up();
      await tester.pumpAndSettle();
      expect(pages.page, 0);
      expect(nav.currentState!.canPop(), isTrue);
    }
    expect(selections, [-10, -10]);
    await tester.dragFrom(const Offset(380, 540), const Offset(-230, 0));
    await tester.pumpAndSettle();
    expect(selections, [-10, -10]);
    await tester.dragFrom(const Offset(8, 540), const Offset(0, -230));
    await tester.pumpAndSettle();
    expect(find.text('entry 0').hitTestable(), findsNothing);
    await tester.dragFrom(const Offset(320, 510), const Offset(-280, 0));
    await tester.pumpAndSettle();
    expect(pages.page, 1);
    await tester.dragFrom(const Offset(8, 130), const Offset(320, 0));
    await tester.pumpAndSettle();
    expect(find.text('previous'), findsOneWidget);
  });
  testWidgets(
    'author mode uses full following independently of groups and restores last author',
    (tester) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final authors = <UpItem>[].obs;
      final opened = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          home: Scaffold(
            body: FollowGroupWheel(
              enabled: true,
              tags: const [],
              selected: 0,
              onSelect: (_) => fail('author wheel changed the active group'),
              authors: authors.toList,
              onAuthor: opened.add,
              pulse: (_) {},
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(8, 540), const Offset(46, 0));
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      authors.addAll([
        UpItem(mid: 41, uname: 'First'),
        UpItem(mid: 42, uname: 'Next'),
      ]);
      await tester.pumpAndSettle();
      final drag = await tester.startGesture(const Offset(8, 540));
      await drag.moveBy(const Offset(48, 0));
      await tester.pump();
      expect(find.text('First'), findsOneWidget);
      await drag.moveBy(const Offset(0, -42));
      await tester.pump();
      expect(find.text('Next'), findsOneWidget);
      await drag.up();
      await tester.pumpAndSettle();
      expect(opened, [42]);
      final cancel = await tester.startGesture(const Offset(380, 540));
      await cancel.moveBy(const Offset(-48, 0));
      await tester.pump();
      expect(find.text('Next'), findsOneWidget);
      await cancel.moveBy(const Offset(-170, 0));
      await cancel.up();
      await tester.pumpAndSettle();
      expect(opened, [42]);
    },
  );
}
