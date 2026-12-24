import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/rank_type.dart';
import 'package:ex_piliplus/pages/hot/mobile_discovery.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _frame(Widget body) => MaterialApp(
  locale: const Locale('zh'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: appLocalizationsDelegates,
  home: Scaffold(
    body: MediaQuery(
      data: const MediaQueryData(
        size: Size(300, 600),
        textScaler: TextScaler.linear(1.6),
      ),
      child: SizedBox(width: 300, child: body),
    ),
  ),
);

void main() {
  testWidgets('Discovery shortcuts stay reachable on narrow screens', (
    tester,
  ) async {
    final actions = <int>[];
    await tester.pumpWidget(
      _frame(
        DiscoveryShortcuts(
          openRank: () => actions.add(1),
          openWeekly: () => actions.add(2),
          openEssentials: () => actions.add(3),
        ),
      ),
    );
    for (final title in ['排行榜', '每周必看', '入站必刷']) {
      await tester.tap(find.text(title));
    }
    expect(actions, [1, 2, 3]);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Rank selector synchronizes horizontal tabs and category menu', (
    tester,
  ) async {
    final controller = TabController(
      length: RankType.values.length,
      vsync: tester,
    );
    addTearDown(controller.dispose);
    int? selected;
    await tester.pumpWidget(
      _frame(
        DiscoveryCategories(controller: controller, onTap: (i) => selected = i),
      ),
    );
    final strings = AppLocalizations.of(tester.element(find.byType(TabBar)));
    await tester.tap(find.text(RankType.anime.localizedLabel(strings)));
    await tester.pumpAndSettle();
    expect(selected, RankType.anime.index);
    await tester.tap(find.byIcon(Icons.expand_more_rounded));
    await tester.pumpAndSettle();
    final target = find.widgetWithText(
      PopupMenuItem<int>,
      RankType.all.localizedLabel(strings),
    );
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(selected, 0);
    expect(controller.index, 0);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Large rank ordinals stay aligned with the first three', (
    tester,
  ) async {
    await tester.pumpWidget(
      _frame(
        Column(
          children: [
            for (final rank in [1, 4, 100])
              DiscoveryRank(position: rank, child: Text('video $rank')),
          ],
        ),
      ),
    );
    expect(
      tester.getTopLeft(find.text('video 100')).dx,
      tester.getTopLeft(find.text('video 1')).dx,
    );
    expect(find.text('100'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
