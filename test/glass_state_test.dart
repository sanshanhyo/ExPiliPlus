import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget app(Widget child) => MaterialApp(
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('zh'),
    home: Scaffold(body: child),
  );
  testWidgets('all thirteen state drawings render with an accent', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        Wrap(
          children: [
            for (final scene in GlassScene.values)
              GlassStateArt(scene, size: 96),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GlassStateArt), findsNWidgets(13));
    expect(tester.takeException(), isNull);
  });
  testWidgets('errors disclose only sanitized diagnostics, retry works', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      app(
        HttpError(
          isSliver: false,
          errMsg: 'SocketException https://foo.test?token=testsecret',
          onReload: () {
            calls++;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('testsecret', findRichText: true), findsNothing);
    await tester.tap(find.text('点击重试'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    await tester.tap(find.text('查看详情'));
    await tester.pumpAndSettle();
    expect(find.textContaining('testsecret', findRichText: true), findsNothing);
    expect(
      find.textContaining('SocketException', findRichText: true),
      findsOneWidget,
    );
  });
}
