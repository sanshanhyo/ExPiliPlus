import 'dart:async';
import 'dart:typed_data';

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/onboarding/view.dart';
import 'package:ex_piliplus/models/common/theme/theme_type.dart';
import 'package:ex_piliplus/utils/config_archive.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

void main() {
  setUpAll(() async {
    // Keep widget state tests independent of filesystem scheduling.
    GStorage.setting = await Hive.openBox<dynamic>(
      'setting',
      bytes: Uint8List(0),
    );
    GStorage.localCache = await Hive.openBox<dynamic>(
      'localCache',
      bytes: Uint8List(0),
    );
  });

  tearDownAll(Hive.close);

  setUp(() async {
    await GStorage.setting.clear();
    await GStorage.localCache.clear();
  });

  Future<AppLocalizations> showArchiveImport(
    WidgetTester tester,
    Future<ImportResult?> Function(BuildContext) importer, {
    VoidCallback? onFinished,
    bool settle = true,
    Future<void> Function()? beforeImport,
  }) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: OnboardingPage(
          archiveImporter: importer,
          onFinished: onFinished,
        ),
      ),
    );
    await tester.tap(find.text(l10n.onboardingGetStarted));
    await tester.pumpAndSettle();
    if (beforeImport != null) await beforeImport();
    await tester.tap(find.text(l10n.onboardingImportArchive));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
    return l10n;
  }

  Future<void> tapPrimary(
    WidgetTester tester,
    String label,
  ) async {
    await tester.tap(
      find.descendant(
        of: find.byType(FilledButton),
        matching: find.text(label),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> closePage(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    Get.reset();
  }

  testWidgets('canceling archive import stays on import step', (tester) async {
    final l10n = await showArchiveImport(tester, (_) async => null);
    expect(find.text(l10n.onboardingImportArchive), findsOneWidget);
    expect(find.text(l10n.onboardingAppearanceTitle), findsNothing);
    expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), isNull);
    await closePage(tester);
  });

  testWidgets('failed archive sections do not advance onboarding', (
    tester,
  ) async {
    final l10n = await showArchiveImport(
      tester,
      (_) async => const ImportResult(
        appliedFiles: {},
        message: 'setting.json could not be restored',
      ),
    );
    expect(find.text(l10n.onboardingImportArchive), findsOneWidget);
    expect(find.text(l10n.onboardingAppearanceTitle), findsNothing);
    await closePage(tester);
  });

  testWidgets('archive import keeps actions busy until it completes', (
    tester,
  ) async {
    final completer = Completer<ImportResult?>();
    final l10n = await showArchiveImport(
      tester,
      (_) => completer.future,
      settle: false,
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final startFresh = find.descendant(
      of: find.byType(FilledButton),
      matching: find.text(l10n.onboardingStartFresh),
    );
    final button = find.ancestor(
      of: startFresh,
      matching: find.byType(FilledButton),
    );
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    completer.complete(null);
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text(l10n.onboardingImportArchive), findsOneWidget);
    await closePage(tester);
  });

  testWidgets('archive import refreshes appearance and waits for finish', (
    tester,
  ) async {
    final finished = Completer<void>();
    final l10n = await showArchiveImport(
      tester,
      (_) async => const ImportResult(
        appliedFiles: {
          ConfigArchive.settingFileName,
          ConfigArchive.accountFileName,
        },
      ),
      beforeImport: () => GStorage.setting.put(
        SettingBoxKey.themeMode,
        ThemeType.dark.index,
      ),
      onFinished: finished.complete,
    );
    expect(find.text(l10n.onboardingAppearanceTitle), findsWidgets);
    expect(
      tester
          .widget<SegmentedButton<ThemeType>>(
            find.byType(SegmentedButton<ThemeType>),
          )
          .selected,
      {ThemeType.dark},
    );
    expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), isNull);
    await tapPrimary(tester, l10n.commonNext);
    expect(find.text(l10n.onboardingArchiveAccountsImported), findsOneWidget);
    await tapPrimary(tester, l10n.commonNext);
    expect(find.text(l10n.onboardingArchiveSettingsImported), findsOneWidget);
    expect(find.text(l10n.onboardingArchiveAccountsImported), findsOneWidget);
    expect(finished.isCompleted, isFalse);
    expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), isNull);
    await tapPrimary(tester, l10n.onboardingStartUsing);
    expect(finished.isCompleted, isTrue);
    expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), 1);
    await closePage(tester);
  });

  testWidgets('partial archive marks only restored account section', (
    tester,
  ) async {
    final l10n = await showArchiveImport(
      tester,
      (_) async => const ImportResult(
        appliedFiles: {ConfigArchive.accountFileName},
        message: 'setting.json could not be restored',
      ),
    );
    expect(find.text(l10n.onboardingAppearanceDescription), findsOneWidget);
    expect(
      find.text(l10n.onboardingAppearanceImportedDescription),
      findsNothing,
    );
    await tapPrimary(tester, l10n.commonNext);
    expect(find.text(l10n.onboardingArchiveAccountsImported), findsOneWidget);
    await tapPrimary(tester, l10n.commonNext);
    expect(find.text(l10n.onboardingUsingDefaultSettings), findsOneWidget);
    expect(find.text(l10n.onboardingArchiveSettingsImported), findsNothing);
    expect(find.text(l10n.onboardingArchiveAccountsImported), findsOneWidget);
    await closePage(tester);
  });

  testWidgets('local import help explains PiliPlus export paths', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await tester.pumpWidget(
      const GetMaterialApp(
        locale: Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: OnboardingPage(),
      ),
    );

    await tester.tap(find.text(l10n.onboardingGetStarted));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip(l10n.onboardingImportHelp));
    await tester.tap(find.byTooltip(l10n.onboardingImportHelp));
    await tester.pumpAndSettle();

    expect(find.text(l10n.onboardingImportHelpTitle), findsOneWidget);
    expect(find.text(l10n.onboardingImportHelpSettingsPath), findsOneWidget);
    expect(find.text(l10n.onboardingImportHelpLoginPath), findsOneWidget);
    expect(find.text(l10n.onboardingImportHelpExportHint), findsOneWidget);

    await tester.tap(find.text(l10n.commonClose));
    await tester.pumpAndSettle();
    expect(find.text(l10n.onboardingImportHelpTitle), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    Get.reset();
  });

  testWidgets('finishing onboarding opened from settings returns to settings', (
    tester,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        initialRoute: '/settings',
        getPages: [
          GetPage<void>(
            name: '/settings',
            page: () => Scaffold(
              body: TextButton(
                onPressed: () => Get.toNamed<void>('/onboarding'),
                child: const Text('Settings marker'),
              ),
            ),
          ),
          GetPage<void>(
            name: '/onboarding',
            page: () => const OnboardingPage(),
          ),
        ],
      ),
    );

    await tester.tap(find.text('Settings marker'));
    await tester.pumpAndSettle();
    expect(Get.previousRoute, isNotEmpty);

    Future<void> tapPrimary(String label) async {
      final button = find.descendant(
        of: find.byType(FilledButton),
        matching: find.text(label),
      );
      expect(button, findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await tapPrimary(l10n.onboardingGetStarted);
    await tapPrimary(l10n.onboardingStartFresh);
    await tapPrimary(l10n.commonNext);
    await tapPrimary(l10n.onboardingSkipSignIn);
    expect(Get.currentRoute, '/onboarding');
    expect(Get.previousRoute, '/settings');
    await tapPrimary(l10n.onboardingStartUsing);

    expect(
      GStorage.localCache.get(LocalCacheKey.onboardingVersion),
      1,
    );
    expect(find.text('Settings marker'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    Get.reset();
  });
}
