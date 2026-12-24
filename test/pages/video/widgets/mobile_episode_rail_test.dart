import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/video/video_detail/episode.dart';
import 'package:ex_piliplus/models_new/video/video_detail/page.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/widgets/mobile_episode_rail.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child, {double scale = 1}) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: Scaffold(
    body: Center(child: SizedBox(width: 290, child: child)),
  ),
);

void main() {
  testWidgets('part rail positions current episode and follows changes', (
    tester,
  ) async {
    final parts = List.generate(80, (i) => Part(part: 'page #$i'));
    int? selection;
    var opened = 0;
    Widget rail(int current) => _app(
      MobileEpisodeRail(
        title: 'Parts',
        episodes: parts,
        current: current,
        onOpen: () => opened++,
        onSelect: (index) => selection = index,
        progress: const GlassProgress(value: .37),
      ),
    );
    await tester.pumpWidget(rail(56));
    await tester.pumpAndSettle();
    expect(find.text('57/80'), findsOneWidget);
    expect(find.text('page #56').hitTestable(), findsOneWidget);
    expect(find.byType(GlassProgress), findsOneWidget);
    await tester.tap(find.text('Parts'));
    expect(opened, 1);
    await tester.pumpWidget(rail(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('page #1'));
    expect(selection, 1);
    await tester.drag(find.byType(ListView), const Offset(-225, 0));
    await tester.pumpAndSettle();
    expect(find.text('page #0').hitTestable(), findsNothing);
  });

  testWidgets(
    'collection and part rails coexist with large text and reverse order',
    (tester) async {
      final episodes = List.generate(5, (i) => EpisodeItem(title: 'Video $i'));
      var opened = false;
      Widget rail(List<EpisodeItem> items, int current) => _app(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MobileEpisodeRail(
              title: 'A long collection title which should truncate',
              episodes: items,
              current: current,
              onOpen: () => opened = true,
              onSelect: (_) {},
            ),
            MobileEpisodeRail(
              title: 'Parts',
              episodes: [
                Part(part: 'P1'),
                Part(part: 'P2'),
              ],
              current: 0,
              onOpen: () {},
              onSelect: (_) {},
            ),
          ],
        ),
        scale: 1.7,
      );
      await tester.pumpWidget(rail(episodes, 4));
      await tester.pumpAndSettle();
      expect(find.byType(ListView), findsNWidgets(2));
      expect(find.text('Video 4').hitTestable(), findsOneWidget);
      await tester.tap(find.text('5/5'));
      expect(opened, isTrue);
      await tester.pumpWidget(rail(episodes.reversed.toList(), 0));
      await tester.pumpAndSettle();
      expect(find.text('1/5'), findsOneWidget);
      expect(find.text('Video 4').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
