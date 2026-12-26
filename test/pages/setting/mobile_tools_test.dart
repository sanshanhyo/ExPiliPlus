import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/home_tab_type.dart';
import 'package:ex_piliplus/models/common/nav_bar_config.dart';
import 'package:ex_piliplus/pages/setting/pages/mobile_tools.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget page(Widget child, {double factor = 1.6, Color seed = Colors.pink}) =>
    MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(colorSchemeSeed: seed),
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(factor)),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(width: 272, child: child),
          ),
        ),
      ),
    );
void main() {
  testWidgets('theme preview controls react without persisting changes', (
    tester,
  ) async {
    await tester.pumpWidget(page(const ThemeControlPreview()));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tester.tap(find.text('播放'));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    await tester.drag(find.byType(Slider), const Offset(35, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(find.byType(Slider)).value, isNot(.62));
    final before = ColorScheme.of(tester.element(find.byType(Slider))).primary;
    await tester.pumpWidget(
      page(const ThemeControlPreview(), seed: Colors.green),
    );
    await tester.pumpAndSettle();
    expect(
      ColorScheme.of(tester.element(find.byType(Slider))).primary,
      isNot(before),
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('font preview uses absolute scale for both video and reply', (
    tester,
  ) async {
    for (final v in [.85, 1.0, 1.6]) {
      await tester.pumpWidget(page(TypeScalePreview(scale: v)));
      for (final f in [
        find.text('走进山海，一段清晨的旅程'),
        find.text('晨雾散开的时候，整片山谷都亮了起来。'),
      ]) {
        expect(f, findsOneWidget);
        expect(
          MediaQuery.textScalerOf(tester.element(f)).scale(15),
          closeTo(15 * v, .01),
        );
      }
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('navigation sample follows new order and drops hidden items', (
    tester,
  ) async {
    await tester.pumpWidget(
      page(
        const BarLayoutPreview(
          items: [NavigationBarType.home, NavigationBarType.dynamics],
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.dynamic_feed_outlined));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.dynamic_feed_rounded), findsOneWidget);
    await tester.pumpWidget(
      page(
        const BarLayoutPreview(
          items: [NavigationBarType.dynamics, NavigationBarType.home],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.byIcon(Icons.dynamic_feed_rounded)).dx,
      lessThan(tester.getCenter(find.byIcon(Icons.home_outlined)).dx),
    );
    await tester.pumpWidget(
      page(const BarLayoutPreview(items: [NavigationBarType.home])),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.home_rounded), findsOneWidget);
    expect(find.byIcon(Icons.dynamic_feed_rounded), findsNothing);
    await tester.pumpWidget(
      page(const BarLayoutPreview(items: HomeTabType.values)),
    );
    await tester.pumpAndSettle();
    expect(find.text('推荐'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
