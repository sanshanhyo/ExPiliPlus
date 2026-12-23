import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/dynamics_detail/view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('mobile post and comment anchors switch in a narrow header', (
    tester,
  ) async {
    var replies = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Material(
          child: Center(
            child: SizedBox(
              width: 146,
              child: StatefulBuilder(
                builder: (context, update) => DynamicSectionTabs(
                  readingReplies: replies,
                  onBody: () => update(() => replies = false),
                  onReplies: () => update(() => replies = true),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('评论'));
    await tester.pumpAndSettle();
    expect(replies, isTrue);
    await tester.tap(find.text('正文'));
    await tester.pumpAndSettle();
    expect(replies, isFalse);
    expect(tester.takeException(), isNull);
  });
}
