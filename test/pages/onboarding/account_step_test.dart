import 'dart:async';

import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/login/controller.dart';
import 'package:ex_piliplus/pages/login/view.dart';
import 'package:flutter/services.dart';
import 'package:ex_piliplus/pages/onboarding/account_step.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> present(
    WidgetTester tester, {
    double width = 630,
    double scale = 1,
    Future<void> Function()? onImport,
    VoidCallback? onSignedIn,
  }) async {
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: width,
              child: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: OnboardingAccountStep(
                  busy: false,
                  isActive: () => true,
                  loadQr: false,
                  accountStatus: null,
                  onImport: onImport ?? () async {},
                  onSignedIn: onSignedIn ?? () => fail('Unexpected login'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  tearDown(Get.reset);

  testWidgets('password and QR share a row above the JSON link', (
    tester,
  ) async {
    await present(tester);
    final fields = find.byType(TextField);
    final qr = find.byKey(const ValueKey('onboarding-account-qr'));
    final link = find.byKey(const ValueKey('onboarding-account-import'));
    expect(fields, findsNWidgets(2));
    expect(tester.widget<TextField>(fields.last).obscureText, isTrue);
    expect(find.byType(VerticalDivider), findsOneWidget);
    expect(
      tester.getTopRight(fields.first).dx,
      lessThan(tester.getTopLeft(qr).dx),
    );
    expect(
      tester.getTopLeft(link).dy,
      greaterThan(tester.getBottomLeft(qr).dy),
    );
    expect(find.textContaining('JSON'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.visibility_off_outlined));
    await tester.pump();
    expect(tester.widget<TextField>(fields.last).obscureText, isFalse);
  });

  testWidgets('narrow account panel stacks fields without clipping', (
    tester,
  ) async {
    await present(tester, width: 230, scale: 1.6);
    expect(find.byType(VerticalDivider), findsNothing);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('onboarding-account-qr'))).dy,
      greaterThan(tester.getBottomLeft(find.byType(TextField).last).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('pending import blocks repeated taps and other sign-in routes', (
    tester,
  ) async {
    var imports = 0;
    final importing = Completer<void>();
    await present(
      tester,
      onImport: () {
        imports++;
        return importing.future;
      },
    );
    final link = find.byKey(const ValueKey('onboarding-account-import'));
    final other = find.byKey(const ValueKey('onboarding-account-more'));
    await tester.tap(link);
    await tester.pump();
    await tester.tap(link);
    await tester.tap(other);
    expect(imports, 1);
    expect(find.byKey(const ValueKey('guide-popup')), findsNothing);
    importing.complete();
    await tester.pumpAndSettle();
    await tester.tap(other);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('guide-popup')), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('guide-popup')), findsNothing);
  });

  testWidgets(
    'guide login popup restores form and signals only verified completion',
    (tester) async {
      var signedIn = 0;
      await present(tester, onSignedIn: () => signedIn++);
      final host = tester.state<OnboardingAccountStepState>(
        find.byType(OnboardingAccountStep),
      );
      final other = find.byKey(const ValueKey('onboarding-account-more'));
      await tester.enterText(find.byType(TextField).first, 'local draft');
      await tester.tap(other);
      await tester.pumpAndSettle();
      expect(host.busy, isTrue);
      expect(Get.isRegistered<LoginPageController>(), isFalse);
      expect(find.byKey(const ValueKey('guide-login-tabs')), findsOneWidget);
      expect(find.byType(Scaffold), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(host.busy, isFalse);
      expect(signedIn, 0);
      expect(find.text('localdraft'), findsOneWidget);
      await tester.tap(other);
      await tester.pumpAndSettle();
      tester.widget<LoginPage>(find.byType(LoginPage)).onSignedIn!();
      await tester.pumpAndSettle();
      expect(signedIn, 1);
      expect(find.byType(LoginPage), findsNothing);
    },
  );

  testWidgets('compact guide popup keeps all login methods available', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await present(tester, width: 260);
    final other = find.byKey(const ValueKey('onboarding-account-more'));
    await tester.ensureVisible(other);
    await tester.tap(other);
    await tester.pumpAndSettle();
    final popup = find.byKey(const ValueKey('guide-popup'));
    expect(tester.getSize(popup).width, lessThan(320));
    expect(tester.getSize(popup).height, lessThan(390));
    final tabs = tester.widget<TabBar>(
      find.byKey(const ValueKey('guide-login-tabs')),
    );
    expect(tabs.controller!.index, 1);
    for (final index in [0, 2, 3, 1]) {
      tabs.controller!.index = index;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsNothing);
  });

  testWidgets('QR refresh drops stale replies and polling stops on exit', (
    tester,
  ) async {
    var active = true;
    final login = LoginPageController(
      inlineQr: true,
      isLoginStepActive: () => active,
      onSignedIn: () => fail('Inactive guide cannot finish login'),
    )..onStart();
    final pending = Completer<LoadingState<({String authCode, String url})>>();
    final latePoll = Completer<Map<String, dynamic>>();
    final stale = login.refreshQRCode(request: () => pending.future);
    var calls = 0;
    final fresh = login.refreshQRCode(
      request: () async =>
          const Success((authCode: 'fixture-2', url: 'test-2')),
      poll: (_) {
        calls++;
        return latePoll.future;
      },
    );
    await fresh;
    pending.complete(const Success((authCode: 'fixture-1', url: 'test-1')));
    await stale;
    expect(login.codeInfo.value.data.url, 'test-2');
    await tester.pump(const Duration(seconds: 1));
    expect(calls, 1);
    active = false;
    latePoll.complete({'status': true});
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 1);
    expect(login.statusQRCode.value, isEmpty);
    login.onDelete();
    expect(login.qrCodeTimer?.isActive, isFalse);
  });

  testWidgets('QR response after disposal cannot start the timer', (
    tester,
  ) async {
    final login = LoginPageController()..onStart();
    final pending = Completer<LoadingState<({String authCode, String url})>>();
    final request = login.refreshQRCode(request: () => pending.future);
    login.onDelete();
    pending.complete(const Success((authCode: 'fixture', url: 'test')));
    await request;
    expect(login.qrCodeTimer, isNull);
  });
}
