import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/common/nav_bar_config.dart';
import 'package:yuri/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:yuri/pages/main/controller.dart';
import 'package:yuri/pages/main/widgets/mobile_studio_navigation.dart';
import 'package:yuri/pages/studio/studio_layout.dart';

class _Main implements MainController {
  @override
  final selectedIndex = 0.obs;
  @override
  final dynCount = 2.obs;
  @override
  DynamicBadgeMode dynamicBadgeMode = DynamicBadgeMode.number;
  @override
  List<NavigationBarType> navigationBars = NavigationBarType.desktopValues;
  @override
  void setIndex(int value) => selectedIndex.value = value;
  bool drawer = false;
  @override
  void toMinePage() {
    drawer = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'mobile reorder maps to stable pages and keeps drawer accessible',
    (tester) async {
      final box = await Hive.openBox<dynamic>(
        'mobile-rail',
        bytes: Uint8List(0),
      );
      addTearDown(box.close);
      StudioLayout.attach(box, mobile: true, tablet: false);
      final main = _Main();
      final layout = StudioLayout.current
          .withItems(.sidebar, [
            'dynamics',
            'mine',
            'home',
            'favorites',
            'history',
            'settings',
          ])
          .withSize(.sidebar, 78);
      Widget app(bool vertical) => MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: vertical ? 80 : 320,
              height: vertical ? 230 : 80,
              child: MobileStudioNavigation(
                controller: main,
                layout: layout,
                vertical: vertical,
                leading: const SizedBox(
                  height: 40,
                  key: ValueKey('user-and-search'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(app(false));
      expect(find.byKey(const ValueKey('user-and-search')), findsNothing);
      await tester.tap(find.byIcon(Icons.dynamic_feed_outlined));
      await tester.pumpAndSettle();
      expect(main.selectedIndex.value, 1);
      await tester.tap(find.byIcon(Icons.person_outline));
      expect(main.drawer, isTrue);
      await tester.pumpWidget(app(true));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('user-and-search')), findsOneWidget);
      await tester.ensureVisible(find.byIcon(Icons.home_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.home_outlined));
      await tester.pumpAndSettle();
      expect(main.selectedIndex.value, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
