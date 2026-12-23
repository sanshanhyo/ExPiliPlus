import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/main/widgets/mobile_personal_drawer.dart';
import 'package:ex_piliplus/pages/main/widgets/mobile_edge_zones.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('wheel zones mirror, and leave status and navigation clear', () {
    const m = MediaQueryData(
      size: Size(390, 844),
      viewPadding: EdgeInsets.only(top: 54, bottom: 34),
    );
    expect(MobileEdgeZones.wheelSide(m, const Offset(3, 200)), 0);
    expect(MobileEdgeZones.wheelSide(m, const Offset(3, 500)), -1);
    expect(MobileEdgeZones.wheelSide(m, const Offset(388, 500)), 1);
    expect(MobileEdgeZones.wheelSide(m, const Offset(120, 500)), 0);
    expect(MobileEdgeZones.wheelSide(m, const Offset(3, 770)), 0);
  });

  testWidgets('only an active wheel reserves the lower drawer edge', (
    tester,
  ) async {
    final host = GlobalKey<MobileDrawerHostState>();
    var active = true;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: MobileDrawerHost(
          key: host,
          hasAuthorWheel: () => active,
          child: const SizedBox.expand(),
        ),
      ),
    );
    Future<void> swipe(double y) async {
      await tester.dragFrom(Offset(5, y), const Offset(340, 0));
      await tester.pumpAndSettle();
    }

    await swipe(370);
    expect(host.currentState!.isDrawerOpen, isFalse);
    await swipe(100);
    expect(host.currentState!.isDrawerOpen, isTrue);
    await tester.dragFrom(const Offset(360, 370), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(host.currentState!.isDrawerOpen, isFalse);
    active = false;
    await swipe(370);
    expect(host.currentState!.isDrawerOpen, isTrue);
  });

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
