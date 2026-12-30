import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:yuri/common/widgets/button/desktop_back_button.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/about/about_version.dart';
import 'package:yuri/pages/about/view.dart';
import 'package:yuri/pages/setting/desktop/desktop_settings_catalog_entries.dart';

void main() {
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'Yuri',
      packageName: 'io.github.sanshanhyo.expiliplus',
      version: '7.8.9',
      buildNumber: '12345',
      buildSignature: '',
    );
  });

  tearDown(Get.reset);

  Future<void> showAbout(
    WidgetTester tester, {
    required Size size,
    Locale locale = const Locale('zh'),
    bool standalone = false,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: standalone
            ? const AboutPage(showDesktopSettingsData: false)
            : const Builder(builder: buildDesktopSettingsAbout),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('desktop About uses the packaged version and project actions', (
    tester,
  ) async {
    await showAbout(tester, size: const Size(844, 675));
    expect(find.text('Yuri'), findsOneWidget);
    expect(find.text(AboutVersion.configured ?? '7.8.9+12345'), findsOneWidget);
    expect(find.textContaining('SNAPSHOT'), findsNothing);
    expect(find.textContaining('N/A'), findsNothing);
    expect(find.textContaining('https://github.com'), findsNothing);
    expect(find.byType(AppBar), findsNothing);
    expect(find.text('开源致谢'), findsOneWidget);
    expect(find.text('PiliPlus'), findsOneWidget);
    expect(find.text('问题反馈'), findsOneWidget);
    expect(find.byKey(const ValueKey('about-source')), findsOneWidget);
    expect(find.byKey(const ValueKey('about-logs')), findsOneWidget);
    expect(find.byKey(const ValueKey('about-reset')), findsOneWidget);
    expect(find.text('清除缓存'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('standalone About uses desktop back only when pushed', (
    tester,
  ) async {
    await showAbout(tester, size: const Size(844, 675), standalone: true);
    final back = find.byType(DesktopBackButton);
    expect(back, findsNothing);
    final navigator = Navigator.of(tester.element(find.byType(AboutPage)))
      ..push<void>(
        MaterialPageRoute(
          builder: (_) => const AboutPage(showDesktopSettingsData: false),
        ),
      );
    await tester.pumpAndSettle();
    expect(back, findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(navigator.canPop(), isFalse);
    expect(back, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reset requires a confirmation and preserves the two choices', (
    tester,
  ) async {
    await showAbout(tester, size: const Size(844, 675));
    await tester.tap(find.byKey(const ValueKey('about-reset')));
    await tester.pumpAndSettle();
    expect(find.byType(SimpleDialog), findsOneWidget);
    expect(find.text('重置可导出的设置'), findsOneWidget);
    expect(find.text('重置所有数据（含登录信息）'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow English About scrolls to reset without overflowing', (
    tester,
  ) async {
    await showAbout(
      tester,
      size: const Size(320, 480),
      locale: const Locale('en'),
      standalone: true,
    );
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('About'), findsOneWidget);
    final reset = find.byKey(const ValueKey('about-reset'));
    await tester.scrollUntilVisible(reset, 160, maxScrolls: 12);
    await tester.pumpAndSettle();
    expect(reset, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
