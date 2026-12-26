import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/article/article_list/article.dart';
import 'package:ex_piliplus/pages/article/widgets/reader_preferences.dart';
import 'package:ex_piliplus/pages/article_list/mobile_collection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('reading preferences survive serialization, clamp invalid ranges and choose a readable paper', () {
    final prefs = ReaderPreferences.from({
      'size': 300,
      'gap': -10,
      'line': 1.55,
      'paper': 3,
      'font': 2,
      'remember': false,
      'justify': true,
    });
    expect(prefs.size, 27);
    expect(prefs.gap, 0);
    expect(prefs.family, 'serif');
    final next = ReaderPreferences.from(prefs.toMap());
    expect(next.toMap(), prefs.toMap());
    expect(
      next.theme(ThemeData.dark()).colorScheme.surface,
      ReaderPaper.green.color,
    );
    expect(next.theme(ThemeData.dark()).brightness, Brightness.light);
    next.paper = ReaderPaper.black;
    expect(next.theme(ThemeData.light()).brightness, Brightness.dark);
    expect(ReaderPreferences.from(null).paper, ReaderPaper.system);
  });
  test(
    'collection resumes most recent matching article across opus and read IDs',
    () {
      final first = ArticleListItemModel(id: 12);
      final second = ArticleListItemModel(id: 9, dynIdStr: '12');
      expect(articleBookmark(first), 'read:12');
      expect(articleBookmark(second), 'opus:12');
      expect(
        lastReadArticle(
          [second, first],
          {'read:12': .9, 'opus:12': .15, 'read:8': .7},
        ),
        same(second),
      );
      expect(lastReadArticle([first], {'opus:12': 1}), isNull);
    },
  );
  testWidgets('Aa sheet supports green paper and narrow screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 690);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final pref = ReaderPreferences.from(null);
    int changes = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showReaderPreferences(context, pref, () => changes++),
              child: const Text('Aa'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Aa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Soft green'));
    await tester.pumpAndSettle();
    expect(pref.paper, ReaderPaper.green);
    expect(changes, 1);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Soft green'), findsNothing);
  });
}
