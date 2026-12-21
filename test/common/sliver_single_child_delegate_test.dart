import 'package:ex_piliplus/common/skeleton/video_card_v.dart';
import 'package:ex_piliplus/common/sliver_single_child_delegate.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:hive_ce/hive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('loading grid stays attached across tab and motion changes', (
    tester,
  ) async {
    const grid = CustomScrollView(
      slivers: [
        SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisExtent: 250,
          ),
          delegate: SliverSingleChildDelegate(
            count: 10,
            child: VideoCardVSkeleton(),
          ),
        ),
      ],
    );
    for (var i = 0; i < 20; i++) {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: i % 4 == 2),
            child: TickerMode(enabled: i.isEven, child: grid),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.takeException(), isNull);
      expect(find.byType(VideoCardVSkeleton), findsWidgets);
      expect(
        tester.binding.transientCallbackCount,
        i % 4 == 0 ? greaterThan(0) : 0,
      );
    }
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('home tabs switch while loading grids resize and reflow', (
    tester,
  ) async {
    GStorage.setting = _Settings();
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final tabs = TabController(length: 3, vsync: tester);
    final keys = List.generate(3, (_) => GlobalKey<RefreshIndicatorState>());
    await tester.pumpWidget(
      MaterialApp(
        home: AnimatedBuilder(
          animation: tabs,
          builder: (_, child) =>
              DesktopContentMotion(revision: tabs.index, child: child!),
          child: tabBarView(
            controller: tabs,
            switchImmediately: true,
            children: [
              for (var index = 0; index < 3; index++)
                ListenableBuilder(
                  listenable: tabs,
                  builder: (_, child) =>
                      TickerMode(enabled: tabs.index == index, child: child!),
                  child: RefreshIndicator(
                    key: keys[index],
                    onRefresh: () async {},
                    child: LayoutBuilder(
                      builder: (_, constraints) {
                        final columns = (constraints.maxWidth / 180)
                            .floor()
                            .clamp(1, 12);
                        return CustomScrollView(
                          slivers: [
                            SliverGrid(
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: columns,
                                    mainAxisExtent: 310,
                                  ),
                              delegate: SliverSingleChildDelegate(
                                count: columns * 3,
                                child: const VideoCardVSkeleton(),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    const widths = [420.0, 1440.0, 768.0, 1920.0, 540.0, 960.0];
    const targets = [1, 2, 0, 2, 1, 0];
    for (var i = 0; i < 48; i++) {
      tester.view.physicalSize = Size(widths[i % widths.length], 680);
      tabs.animateTo(targets[i % targets.length]);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.takeException(), isNull);
      expect(find.byKey(keys[tabs.index]), findsOneWidget);
      expect(find.byType(VideoCardVSkeleton), findsWidgets);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    tabs.dispose();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(tester.binding.transientCallbackCount, 0);
  });
}

class _Settings extends Fake implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;
}
