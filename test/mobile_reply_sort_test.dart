import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/reply/reply_sort_type.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/desktop_reply_toolbar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('mobile sort selects both tabs at large text scale', (
    tester,
  ) async {
    var selected = ReplySortType.hot;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Scaffold(
          body: Center(
            child: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.7)),
              child: StatefulBuilder(
                builder: (context, setState) => MobileReplySort(
                  selected: selected,
                  onChanged: (sort) => setState(() => selected = sort),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('最新'));
    await tester.pumpAndSettle();
    expect(selected, ReplySortType.time);
    await tester.tap(find.text('热门'));
    await tester.pumpAndSettle();
    expect(selected, ReplySortType.hot);
  });
}
