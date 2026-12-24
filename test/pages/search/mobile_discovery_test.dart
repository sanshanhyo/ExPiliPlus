import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/search/suggest.dart';
import 'package:ex_piliplus/models_new/search/search_trending/list.dart';
import 'package:ex_piliplus/pages/search/widgets/mobile_discovery.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget frame(Widget body) => MaterialApp(
  locale: const Locale('en'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: appLocalizationsDelegates,
  home: Scaffold(
    body: MediaQuery(
      data: const MediaQueryData(
        size: Size(300, 600),
        textScaler: TextScaler.linear(1.5),
      ),
      child: SizedBox(width: 300, child: body),
    ),
  ),
);

void main() {
  testWidgets('Pinned hot searches do not change rank or submitted term', (
    tester,
  ) async {
    String? selected;
    final items = [
      SearchTrendingItemModel(keyword: 'pin', showName: 'Pinned'),
      SearchTrendingItemModel(
        keyword: 'actual query',
        showName: 'Display',
        recommendReason: 'Popular',
      ),
    ];
    await tester.pumpWidget(
      frame(
        CustomScrollView(
          slivers: [
            MobileSearchRanks(
              items: items,
              pinned: 1,
              onSelect: (s) => selected = s,
            ),
          ],
        ),
      ),
    );
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsNothing);
    expect(find.text('Popular'), findsOneWidget);
    await tester.tap(find.text('Display'));
    expect(selected, 'actual query');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Suggestion fill is distinct from search and supports markup', (
    tester,
  ) async {
    String? selected;
    String? filled;
    await tester.pumpWidget(
      frame(
        MobileSuggestions(
          items: [
            SearchSuggestItem.fromJson({
              'term': 'alpha beta',
              'name': '<em>alpha</em> beta',
            }),
          ],
          onFill: (s) => filled = s,
          onSelect: (s) => selected = s,
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.north_west_rounded));
    expect(filled, 'alpha beta');
    expect(selected, isNull);
    await tester.tap(find.text('alpha beta', findRichText: true));
    expect(selected, 'alpha beta');
    expect(tester.takeException(), isNull);
  });
}
