import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/router/desktop_page_route.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class _RouteObserver extends NavigatorObserver {
  final routes = <DesktopPageRoute<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is DesktopPageRoute<dynamic>) routes.add(route);
  }
}

class _Alias extends GetMiddleware {
  @override
  RouteSettings redirect(String? route) =>
      const RouteSettings(name: '/watch/84?source=alias', arguments: 'alias');
}

void main() {
  tearDown(Get.reset);

  testWidgets('prediction opens in a half-width panel unless expanded', (
    tester,
  ) async {
    await tester.pumpWidget(
      AppMaterialApp(
        initialRoute: '/',
        getPages: [
          GetPage(name: '/', page: () => const Text('Home')),
          GetPage(
            name: '/prediction',
            page: () => const SizedBox.expand(key: ValueKey('prediction')),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    Get.toNamed<void>('/prediction');
    await tester.pumpAndSettle();
    final page = find.byKey(const ValueKey('prediction'));
    expect(find.byType(DesktopSidePanelScope), findsOneWidget);
    expect(tester.getSize(page).width, 400);
    Get.offNamed<void>(
      '/prediction',
      parameters: {'fullscreen': '1'},
      preventDuplicates: false,
    );
    await tester.pumpAndSettle();
    expect(find.byType(DesktopSidePanelScope), findsNothing);
    expect(tester.getSize(page).width, 800);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('named pages zoom in and out over the original 500ms', (
    tester,
  ) async {
    final observer = _RouteObserver();
    await tester.pumpWidget(
      AppMaterialApp(
        initialRoute: '/',
        defaultTransition: Transition.zoom,
        navigatorObservers: [observer],
        getPages: [
          GetPage(name: '/', page: () => const Text('Home')),
          GetPage(name: '/detail', page: () => const Text('Detail')),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final root = observer.routes.single;

    Get.toNamed<void>('/detail');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final detail = observer.routes.last;
    expect(detail.transitionDuration, DesktopPageRoute.predictionDuration);
    expect(detail.reverseTransitionDuration, detail.transitionDuration);
    expect(detail.animation!.value, inExclusiveRange(0, 1));
    expect(root.secondaryAnimation!.value, detail.animation!.value);
    await tester.pumpAndSettle();
    expect(find.text('Detail'), findsOneWidget);

    Get.key.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(detail.animation!.value, inExclusiveRange(0, 1));
    expect(root.secondaryAnimation!.value, detail.animation!.value);
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'initial deep link keeps GetX parameters, redirects and bindings',
    (
      tester,
    ) async {
      final observer = _RouteObserver();
      var bindingCalls = 0;
      await tester.pumpWidget(
        AppMaterialApp(
          initialRoute: '/watch/42?source=initial',
          defaultTransition: Transition.zoom,
          navigatorObservers: [observer],
          getPages: [
            GetPage(
              name: '/watch/:id',
              parameters: const {'fixed': 'page'},
              binding: BindingsBuilder(() {
                bindingCalls++;
                Get.put('binding', tag: 'desktop-route-test');
              }),
              page: () => Text(
                '${Get.parameters['id']} ${Get.parameters['source']} '
                '${Get.parameters['fixed']} '
                '${Get.find<String>(tag: 'desktop-route-test')}',
              ),
            ),
            GetPage(
              name: '/alias',
              middlewares: [_Alias()],
              page: () => const Text('Redirect source'),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(observer.routes.single.settings.name, '/watch/42?source=initial');
      expect(bindingCalls, 1);
      expect(find.text('42 initial page binding'), findsOneWidget);

      Get.toNamed<void>('/alias');
      await tester.pumpAndSettle();
      expect(observer.routes.last.settings.name, '/watch/84?source=alias');
      expect(observer.routes.last.settings.arguments, 'alias');
      expect(bindingCalls, 2);
      expect(find.text('84 alias page binding'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'unknown route arguments and explicit transitions are preserved',
    (
      tester,
    ) async {
      final observer = _RouteObserver();
      await tester.pumpWidget(
        AppMaterialApp(
          initialRoute: '/home',
          defaultTransition: Transition.fadeIn,
          navigatorObservers: [observer],
          getPages: [GetPage(name: '/home', page: () => const Text('Home'))],
          unknownRoute: GetPage(
            name: '/not-found',
            page: () => Text('Unknown ${Get.arguments}'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Get.toNamed<void>('/missing', arguments: 'payload');
      await tester.pumpAndSettle();
      final route = observer.routes.last;
      expect(route.settings.name, '/not-found');
      expect(find.text('Unknown payload'), findsOneWidget);
      expect(route.transitionDuration, const Duration(milliseconds: 220));
      expect(
        route.reverseTransitionDuration,
        const Duration(milliseconds: 160),
      );

      Get.rootController.defaultTransition = Transition.noTransition;
      expect(route.transitionDuration, Duration.zero);
      expect(route.reverseTransitionDuration, Duration.zero);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
