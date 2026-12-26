import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/pgc_review_type.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_review/list.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_review/author.dart';
import 'package:ex_piliplus/pages/pgc_review/mobile_review.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> show(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(320, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData.fromView(tester.view)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'review tabs keep current write destination and reselect action',
    (tester) async {
      final tabs = TabController(length: 2, vsync: tester);
      addTearDown(tabs.dispose);
      PgcReviewType? written;
      int? reselected;
      await show(
        tester,
        MobileReviewTabs(
          controller: tabs,
          onReselect: (i) => reselected = i,
          onWrite: (type) => written = type,
        ),
      );
      await tester.tap(find.byIcon(Icons.edit_outlined));
      expect(written, PgcReviewType.long);
      await tester.tap(find.byType(Tab).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Tab).last);
      await tester.tap(find.byIcon(Icons.edit_outlined));
      expect(written, PgcReviewType.short);
      expect(reselected, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'long review keeps author and article separate on a narrow display',
    (tester) async {
      var article = false, author = false;
      await show(
        tester,
        MobileReviewRow(
          item: PgcReviewItemModel(
            score: 4,
            author: Author(
              uname: 'An unusually long author name in a very small window',
            ),
            pushTimeStr: 'December 24, 2026',
            title: 'A long review',
            content: 'Sample text',
          ),
          long: true,
          open: () => article = true,
          author: () => author = true,
        ),
      );
      await tester.tap(find.textContaining('An unusually'));
      expect(author, true);
      expect(article, false);
      await tester.tap(find.text('A long review'));
      expect(article, true);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('short review editor supports touch rating and sharing', (
    tester,
  ) async {
    final text = TextEditingController();
    addTearDown(text.dispose);
    var score = 0, share = false;
    await show(
      tester,
      MobileReviewEditor(
        name: 'Series',
        score: 0,
        onScore: (v) => score = v,
        controller: text,
        share: share,
        onShare: (v) => share = v,
        onPost: null,
        editing: false,
      ),
    );
    await tester.tap(find.byTooltip('4 / 5'));
    expect(score, 4);
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    expect(share, true);
    expect(tester.takeException(), isNull);
  });
}
