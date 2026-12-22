import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/main/widgets/mobile_personal_drawer.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'drawer retains menu while hidden, but refreshes changed account',
    (tester) async {
      final host = GlobalKey<MobileDrawerHostState>();
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: MobileDrawerHost(
            key: host,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final profile = find.text('点击登录', skipOffstage: false);
      final menu = find.byIcon(Icons.history_rounded, skipOffstage: false);
      expect(menu, findsNothing);
      host.currentState!.openDrawer();
      await tester.pumpAndSettle();
      final first = tester.element(menu);
      final oldProfile = tester.element(profile);
      host.currentState!.closeDrawer();
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.history_rounded), findsNothing);
      expect(tester.element(menu), same(first));
      expect(TickerMode.getValuesNotifier(first).value.enabled, isFalse);
      await tester.tapAt(const Offset(100, 200));
      await tester.pump();
      expect(taps, 1);
      Accounts.mainRevision.value++;
      await tester.pump();
      host.currentState!.openDrawer();
      await tester.pumpAndSettle();
      expect(tester.element(menu), same(first));
      expect(tester.element(profile), isNot(same(oldProfile)));
      expect(TickerMode.getValuesNotifier(first).value.enabled, isTrue);
    },
  );
}
