import 'package:ex_piliplus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_model.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_type.dart';
import 'package:ex_piliplus/models/common/sponsor_block/skip_type.dart';
import 'package:ex_piliplus/pages/danmaku_block/mobile_rules.dart';
import 'package:ex_piliplus/pages/sponsor_block/mobile_segments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('zh'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: appLocalizationsDelegates,
  home: child,
);

void main() {
  testWidgets('filter then select and delete only visible rules by identity', (
    tester,
  ) async {
    final removed = <int>[];
    final controller = TabController(length: 2, vsync: tester);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        MobileRules(
          tabs: controller,
          add: () {},
          groups: [
            MobileRuleGroup('关键词', Icons.text_fields, [
              for (final (i, name) in ['first', 'beta', 'better'].indexed)
                MobileBlockRule(i, name, () async {
                  removed.add(i);
                }),
            ]),
            const MobileRuleGroup('用户', Icons.person, []),
          ],
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'BE');
    await tester.pumpAndSettle();
    expect(find.text('first'), findsNothing);
    await tester.longPress(find.text('beta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全选'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(removed, isEmpty);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(TextButton, '删除'),
      ),
    );
    await tester.pumpAndSettle();
    expect(removed, [1, 2]);
  });

  testWidgets(
    'segment timeline uses source ranges and only community rows offer votes',
    (tester) async {
      SegmentModel? selected;
      final items = [
        for (final local in [true, false])
          SegmentModel(
            uuid: 'id-$local',
            segmentType: SegmentType.sponsor,
            segment: local ? (1000, 2500) : (3000, 5000),
            skipType: SkipType.skipManually,
            isLocal: local,
          ),
      ];
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => MobileSegmentSheet(
                    durationMs: 10000,
                    entries: items,
                    color: (_) => Colors.green,
                    onSeek: (e) => selected = e,
                    onSkip: (_) => fail('row tap should seek to start'),
                    onVote: (_) => fail('unexpected vote'),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.more_horiz_rounded), findsOneWidget);
      final timeline = tester.widget<SegmentProgressBar>(
        find.byType(SegmentProgressBar),
      );
      expect(timeline.segments.first.start, .1);
      expect(timeline.segments.last.end, .5);
      await tester.tap(find.byType(ListTile).first);
      await tester.pumpAndSettle();
      expect(selected, same(items.first));
    },
  );
}
