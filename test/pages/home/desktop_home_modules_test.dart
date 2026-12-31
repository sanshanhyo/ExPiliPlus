import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/models/common/desktop_sidebar_shortcut.dart';
import 'package:yuri/pages/home/widgets/desktop_home_modules.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/pages/studio/studio_group_view.dart';

void main() {
  testWidgets('module reorder keeps the feed and header alive', (tester) async {
    Widget page(List<String>? items) => MaterialApp(
      home: Scaffold(
        body: HomeModuleStack(
          items: items,
          header: const SizedBox(height: 48, child: TextField()),
          feed: ListView.builder(
            itemCount: 50,
            itemBuilder: (_, i) => SizedBox(height: 50, child: Text('item $i')),
          ),
          modules: const {
            'quick': SizedBox(height: 46, child: Text('Quick')),
            'recent': SizedBox(height: 66, child: Text('Recent')),
          },
        ),
      ),
    );
    await tester.pumpWidget(page(null));
    expect(find.text('Recent'), findsNothing);
    expect(tester.getTopLeft(find.byType(ListView)).dy, 48);
    await tester.enterText(find.byType(TextField), 'Yuri');
    final scroll = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    scroll.position.jumpTo(350);
    await tester.pumpWidget(page(['recent', 'feed', 'quick', 'header']));
    expect(tester.getTopLeft(find.byType(ListView)).dy, 66);
    expect(tester.getTopLeft(find.text('Quick')).dy, 506);
    expect(tester.getTopLeft(find.byType(TextField)).dy, 552);
    expect(find.text('Yuri'), findsOneWidget);
    expect(scroll.mounted, isTrue);
    expect(scroll.position.pixels, 350);
    await tester.pumpWidget(page(['feed', 'quick', 'quick', 'unknown']));
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Quick'), findsOneWidget);
    expect(find.text('Recent'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('sidebar resolves the same items as the editor after size changes and resets', () {
    final original = const StudioLayout().withSize(.sidebar, 90);
    expect(original.resolvedItems(.sidebar), StudioArea.sidebar.defaults);
    const items = ['offline', 'history', 'divider', 'messages', 'favorites'];
    final configured = original.withItems(.sidebar, items);
    expect(configured.resolvedItems(.sidebar), items);
    expect(configured.withItems(.sidebar, []).resolvedItems(.sidebar), isEmpty);
    expect(
      configured.reset(.sidebar).resolvedItems(.sidebar),
      StudioArea.sidebar.defaults,
    );
  });

  test('all sidebar destinations are available in the layout editor', () {
    expect(
      StudioArea.sidebar.options,
      containsAll(DesktopSidebarShortcut.values.map((item) => item.name)),
    );
  });

  testWidgets('nested rows collapse without hiding the content feed', (
    tester,
  ) async {
    final group = StudioGroup(
      horizontal: true,
      children: [
        StudioGroup(horizontal: false, children: const ['quick', 'recent']),
        'quick#1',
      ],
    );
    final tree = StudioGroup(
      horizontal: false,
      children: ['header', group, 'feed'],
    );
    Widget page(double width) => MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          height: 300,
          child: HomeModuleStack(
            items: tree.leaves.toList(),
            tree: tree,
            gap: 8,
            header: const SizedBox(height: 48),
            feed: const ColoredBox(
              color: Colors.black,
              key: ValueKey('content'),
            ),
            modules: const {
              'recent': SizedBox(height: 66, child: Text('Recent')),
              'quick': SizedBox(height: 46, child: Text('Quick')),
            },
          ),
        ),
      ),
    );
    await tester.pumpWidget(page(600));
    expect(
      tester.getTopLeft(find.text('Quick').first).dy,
      tester.getTopLeft(find.text('Quick').last).dy,
    );
    expect(tester.getTopLeft(find.text('Quick').last).dx, 304);
    await tester.pumpWidget(page(320));
    expect(tester.getTopLeft(find.text('Quick').last).dx, 0);
    expect(
      tester.getTopLeft(find.text('Quick').last).dy,
      greaterThan(tester.getTopLeft(find.text('Recent')).dy),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('content'))).height,
      greaterThan(70),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(StudioGroupView), findsNWidgets(3));
  });
}
