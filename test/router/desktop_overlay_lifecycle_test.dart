import 'dart:async';

import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_mini_player.dart';
import 'package:ex_piliplus/router/desktop_page_route.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  tearDown(Get.reset);
  testWidgets(
    'root overlays survive rapid panel and route reversals while resizing',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        AppMaterialApp(
          defaultTransition: Transition.fadeIn,
          initialRoute: '/',
          builder: FlutterSmartDialog.init(
            builder: (context, child) => DesktopMiniPlayerHost(child: child!),
          ),
          navigatorObservers: [FlutterSmartDialog.observer],
          getPages: [
            GetPage(
              name: '/',
              page: () => const Scaffold(body: Text('home')),
            ),
            GetPage(
              name: '/detail',
              page: () => const Scaffold(body: Text('detail')),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final nav = Get.key.currentState!;
      for (int i = 0; i < 32; i++) {
        unawaited(nav.pushNamed<void>('/detail'));
        await tester.pump(const Duration(milliseconds: 16));
        unawaited(
          showDesktopSidePanel(
            nav.overlay!.context,
            routeName: '/panel',
            builder: (_) => const Scaffold(body: Text('panel')),
          ),
        );
        await tester.pump(const Duration(milliseconds: 16));
        tester.view.physicalSize = Size(i.isEven ? 420 : 1536, 770);
        nav.pop();
        await tester.pump(const Duration(milliseconds: 16));
        nav.pop();
        await tester.pump(const Duration(milliseconds: 32));
        expect(tester.takeException(), isNull);
      }
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect(openDesktopSidePanels.value, 0);
      expect(nav.canPop(), isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
