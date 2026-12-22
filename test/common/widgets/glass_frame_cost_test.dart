import 'package:ex_piliplus/common/skeleton/skeleton.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/floating_notice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('countdown and progress animate without resizing render boxes', (
    tester,
  ) async {
    final key = GlobalKey<NavigatorState>();
    final value = ValueNotifier(0.0);
    addTearDown(value.dispose);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        home: Scaffold(
          body: ValueListenableBuilder<double>(
            valueListenable: value,
            builder: (_, v, _) => GlassProgress(value: v),
          ),
        ),
      ),
    );
    for (var i = 0; i < 3; i++) {
      NoticeChannel().show(
        key.currentState!.overlay!,
        notice: FloatingNotice(icon: Icons.info, message: 'Notice $i'),
      );
    }
    await tester.pump();
    value.value = 1;
    await tester.pump();
    var resized = 0;
    final sizes = <RenderBox, Size>{};
    for (var i = 0; i <= 120; i++) {
      await tester.pump(const Duration(milliseconds: 8));
      for (final box in tester.allRenderObjects.whereType<RenderBox>()) {
        if (!box.hasSize) continue;
        if (sizes.containsKey(box) && sizes[box] != box.size) resized++;
        sizes[box] = box.size;
      }
    }
    debugPrint('120 frames: $resized render-box size changes');
    expect(resized, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('all active skeletons share a ticker and release it when hidden', (
    tester,
  ) async {
    Widget group(bool active) => MaterialApp(
      home: TickerMode(
        enabled: active,
        child: Wrap(
          children: List.generate(
            24,
            (_) => const Skeleton(child: SizedBox.square(dimension: 40)),
          ),
        ),
      ),
    );
    await tester.pumpWidget(group(true));
    await tester.pump(const Duration(milliseconds: 16));
    debugPrint(
      '24 skeletons: ${tester.binding.transientCallbackCount} scheduled callbacks',
    );
    expect(tester.binding.transientCallbackCount, 1);
    await tester.pumpWidget(group(false));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(group(true));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.binding.transientCallbackCount, 0);
  });
}
