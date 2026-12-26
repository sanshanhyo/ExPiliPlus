import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/login/brand_mark.dart';
import 'package:ex_piliplus/pages/login/view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  tearDown(Get.reset);

  Future<void> present(WidgetTester tester, {double scale = 1}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(336, 690);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const LoginPage.mobilePreview(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'mobile identity transitions into forms and back without sending anything',
    (tester) async {
      await present(tester);
      final mark = find.byType(LoginBrandMark);
      expect(mark, findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      final height = tester.getSize(mark).height;
      await tester.tap(find.byKey(const ValueKey('login-sms')));
      await tester.pumpAndSettle();
      expect(tester.getSize(mark).height, lessThan(height));
      expect(find.byType(GlassCodeField), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '123');
      await tester.tap(find.byKey(const ValueKey('login-tab-0')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).last).obscureText,
        isTrue,
      );
      await tester.tap(find.byKey(const ValueKey('login-tab-1')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        '123',
      );
      await tester.tap(find.byKey(const ValueKey('login-back')));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('QR and Cookie remain accessible on a narrow, large-text phone', (
    tester,
  ) async {
    await present(tester, scale: 1.4);
    await tester.tap(find.byKey(const ValueKey('login-qr')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.qr_code_2), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('login-tab-3')));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('login-qr')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
