import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/common/widgets/retained_page_activity.dart';
import 'package:yuri/pages/main/mobile_page_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _KeptPage extends StatefulWidget {
  const _KeptPage({required this.child});
  final Widget child;

  @override
  State<_KeptPage> createState() => _KeptPageState();
}

class _KeptPageState extends State<_KeptPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

void main() {
  testWidgets('offscreen live waves stop and resume over 100 page switches', (
    tester,
  ) async {
    final pages = MobilePageController(initialPage: 0);
    addTearDown(pages.dispose);
    const activity = _KeptPage(
      child: Row(
        children: [
          GlassMotion.wave(),
          GlassMotion.wave(),
          GlassMotion.wave(),
          GlassMotion.wave(),
          GlassMotion.wave(),
          GlassMotion.wave(),
        ],
      ),
    );
    Widget app(bool gated) => MaterialApp(
      home: PageView(
        controller: pages,
        children: [
          if (gated)
            RetainedPageActivity.page(
              controller: pages,
              index: 0,
              child: activity,
            )
          else
            activity,
          const SizedBox.expand(),
        ],
      ),
    );
    final binding = tester.binding;
    const tick = Duration(milliseconds: 16);
    Future<int> sample() async {
      await tester.pump();
      await tester.pump(tick);
      return binding.transientCallbackCount;
    }

    // Counterfactual: the same retained tab without our page-activity gate.
    await tester.pumpWidget(app(false));
    await pages.select(1, animated: false);
    final baseline = await sample();
    expect(baseline, greaterThanOrEqualTo(6));
    await pages.select(0, animated: false);
    await tester.pumpWidget(app(true));
    final state = tester.state(find.byType(_KeptPage));
    for (var i = 0; i < 100; i++) {
      await pages.select(1 - i % 2, animated: false);
      expect(await sample(), i.isEven ? 0 : baseline);
    }
    expect(tester.state(find.byType(_KeptPage)), same(state));

    // A reversal before the end of the transition must not mute this page.
    final first = pages.select(1, animated: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    expect(pages.progress, inExclusiveRange(0, 1));
    expect(TickerMode.valuesOf(state.context).enabled, isTrue);
    final reverse = pages.select(0, animated: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await Future.wait([first, reverse]);
    expect(await sample(), baseline);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(await sample(), 0);
  });

  testWidgets('category transitions keep endpoints live and mute cached tabs', (
    tester,
  ) async {
    final tabs = TabController(vsync: tester, length: 3);
    addTearDown(tabs.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: [
            for (var i = 0; i < 3; i++)
              RetainedPageActivity.tab(
                controller: tabs,
                index: i,
                child: GlassMotion.wave(key: ValueKey(i)),
              ),
          ],
        ),
      ),
    );
    List<bool> active() => [
      for (var i = 0; i < 3; i++)
        TickerMode.valuesOf(tester.element(find.byKey(ValueKey(i)))).enabled,
    ];
    expect(active(), [true, false, false]);
    tabs.offset = .35;
    await tester.pump();
    expect(active(), [true, true, false]);
    tabs.offset = 0;
    await tester.pump();
    expect(active(), [true, false, false]);
    tabs.animateTo(2);
    await tester.pump();
    expect(active(), [true, false, true]);
    await tester.pump(const Duration(milliseconds: 500));
    expect(active(), [false, false, true]);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.binding.transientCallbackCount, 0);
  });
}
