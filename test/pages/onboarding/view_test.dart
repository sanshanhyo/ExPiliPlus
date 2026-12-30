import 'package:yuri/common/widgets/glass_motion.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/onboarding/view.dart';
import 'package:yuri/router/desktop_page_route.dart';
import 'package:yuri/models/common/account_type.dart';
import 'package:yuri/models/common/theme/theme_type.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/config_archive.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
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
    GStorage.video = await Hive.openBox<dynamic>(
      'video',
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
          loadQr: false,
          pickBackup: () async => Uint8List.fromList([0x50, 0x4b, 3, 4]),
          archiveImporter: (context, _) => importer(context),
          onFinished: onFinished,
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (beforeImport != null) await beforeImport();
    await tester.ensureVisible(find.text(l10n.onboardingImportBackup));
    await tester.tap(find.text(l10n.onboardingImportBackup));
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

  testWidgets('Enter and numpad Enter advance once per press and finish', (
    tester,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    var finished = 0;
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: OnboardingPage(loadQr: false, onFinished: () => finished++),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(find.text(l10n.onboardingWelcomeTitle), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('guide-transfer-help')));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text(l10n.onboardingWelcomeTitle), findsOneWidget);
    expect(find.byKey(const ValueKey('guide-popup')), findsOneWidget);
    await tester.tap(find.byTooltip(l10n.commonClose));
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text(l10n.onboardingAppearanceTitle), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
    await tester.pumpAndSettle();
    expect(find.text(l10n.onboardingPreferencesTitle), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text(l10n.onboardingAccountTitle), findsOneWidget);
    final input = find.byType(TextField).first;
    await tester.tap(input);
    await tester.pump();
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'abc',
        composing: TextRange(start: 0, end: 3),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.text(l10n.onboardingAccountTitle), findsOneWidget);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(finished, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(finished, 1);
    await closePage(tester);
  });

  Future<void> openCompletion(
    WidgetTester tester,
    VoidCallback onFinished, {
    bool reduceMotion = false,
  }) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduceMotion),
          child: OnboardingPage(loadQr: false, onFinished: onFinished),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('guide-welcome-art')), findsOneWidget);
    await tapPrimary(tester, l10n.onboardingGetStarted);
    await tapPrimary(tester, l10n.commonNext);
    await tapPrimary(tester, l10n.commonNext);
    expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), isNull);
    await tester.tap(find.byKey(const ValueKey('guide-continue')));
    await tester.pump();
    expect(find.byKey(const ValueKey('guide-complete-art')), findsOneWidget);
    expect(find.byKey(const ValueKey('guide-continue')), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
  }

  testWidgets('completion animates once then finishes without a button', (
    tester,
  ) async {
    var calls = 0;
    await openCompletion(tester, () => calls++);
    await tester.pump(const Duration(milliseconds: 700));
    expect(calls, 0);
    expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), isNull);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), 1);
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 1);
    await closePage(tester);
  });

  testWidgets('completion waits for a covering route to close', (tester) async {
    var calls = 0;
    await openCompletion(tester, () => calls++);
    await tester.pumpAndSettle();
    final nav = Navigator.of(tester.element(find.byType(OnboardingPage)));
    unawaited(
      nav.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Overlay')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Overlay'), findsOneWidget);
    expect(calls, 0);
    nav.pop();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(calls, 1);
    await closePage(tester);
  });

  testWidgets('first-run popup returns to the existing home automatically', (
    tester,
  ) async {
    final old = Accounts.main;
    Accounts.accountMode[AccountType.main.index] = LoginAccount(
      BiliCookieJar.fromJson({'DedeUserID': '123', 'bili_jct': 'test-only'}),
      null,
      null,
    );
    addTearDown(() => Accounts.accountMode[AccountType.main.index] = old);
    await tester.pumpWidget(
      const GetMaterialApp(
        locale: Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Text('Home marker')),
      ),
    );
    await tester.pumpAndSettle();
    final home = tester.element(find.text('Home marker'));
    unawaited(
      Navigator.of(home).push(
        OnboardingRoute(
          firstRun: true,
          settings: const RouteSettings(name: '/onboarding'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byKey(const ValueKey('guide-continue')));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const ValueKey('guide-complete-art')), findsOneWidget);
    expect(find.byKey(const ValueKey('guide-continue')), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingPage), findsNothing);
    expect(tester.element(find.text('Home marker')), same(home));
    expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), 1);
    await closePage(tester);
  });

  testWidgets('reduced motion still completes automatically', (tester) async {
    var calls = 0;
    await openCompletion(tester, () => calls++, reduceMotion: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(calls, 1);
    await closePage(tester);
  });

  testWidgets('disposing the completion page cancels pending finish', (
    tester,
  ) async {
    var calls = 0;
    await openCompletion(tester, () => calls++);
    await tester.pumpAndSettle();
    expect(calls, 0);
    await closePage(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 0);
    expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), isNull);
  });

  testWidgets('back on the last page cancels completion and allows retry', (
    tester,
  ) async {
    var calls = 0;
    await openCompletion(tester, () => calls++);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 0);
    expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), isNull);
    await tester.tap(find.byKey(const ValueKey('guide-continue')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(calls, 1);
    await closePage(tester);
  });

  test('each welcome subtitle has two balanced, intentional lines', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      final lines = l10n.onboardingWelcomeSubtitle.split('\n');
      expect(lines, hasLength(2));
      expect(lines.every((line) => line.trim().length >= 8), isTrue);
    }
  });

  testWidgets('welcome skips setup without applying defaults', (tester) async {
    await GStorage.setting.put(SettingBoxKey.themeMode, ThemeType.dark.index);
    var finished = 0;
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: OnboardingPage(onFinished: () => finished++),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('guide-skip')));
    await tester.pumpAndSettle();
    expect(finished, 1);
    expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), 1);
    expect(GStorage.setting.toMap(), {
      SettingBoxKey.themeMode: ThemeType.dark.index,
    });
    await closePage(tester);
  });

  testWidgets(
    'skip midway works on narrow screens and respects current choices',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var finished = false;
      final l10n = await showArchiveImport(
        tester,
        (_) async => null,
        onFinished: () => finished = true,
      );
      await tapPrimary(tester, l10n.onboardingGetStarted);
      await tapPrimary(tester, l10n.commonNext);
      expect(find.text(l10n.onboardingPreferencesTitle), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('guide-skip')));
      await tester.pumpAndSettle();
      expect(finished, isTrue);
      expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), 1);
      expect(GStorage.setting.isEmpty, isTrue);
      await closePage(tester);
    },
  );

  testWidgets(
    'replay reports the active account and leaves newer markers untouched',
    (tester) async {
      await GStorage.localCache.put(LocalCacheKey.onboardingVersion, 7);
      final old = Accounts.main;
      Accounts.accountMode[AccountType.main.index] = LoginAccount(
        BiliCookieJar.fromJson({'DedeUserID': '123', 'bili_jct': 'test-only'}),
        null,
        null,
      );
      addTearDown(() => Accounts.accountMode[AccountType.main.index] = old);
      final l10n = await showArchiveImport(
        tester,
        (_) async => null,
        onFinished: () {},
      );
      await tapPrimary(tester, l10n.onboardingGetStarted);
      await tapPrimary(tester, l10n.commonNext);
      await tapPrimary(tester, l10n.commonNext);
      expect(find.text(l10n.onboardingSignedInMid(123)), findsOneWidget);
      await tapPrimary(tester, l10n.onboardingKeepAccount);
      expect(find.text(l10n.onboardingNotSignedIn), findsNothing);
      expect(find.text(l10n.onboardingSignedInMid(123)), findsNothing);
      expect(find.byKey(const ValueKey('guide-continue')), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), 7);
      await closePage(tester);
    },
  );

  testWidgets('canceling archive import stays on import step', (tester) async {
    final l10n = await showArchiveImport(tester, (_) async => null);
    expect(find.text(l10n.onboardingImportBackup), findsOneWidget);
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
    expect(find.text(l10n.onboardingImportBackup), findsOneWidget);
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
    expect(find.byType(GlassMotion), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.text(l10n.onboardingAppearanceTitle), findsNothing);
    final startFresh = find.descendant(
      of: find.byType(FilledButton),
      matching: find.text(l10n.onboardingGetStarted),
    );
    final button = find.ancestor(
      of: startFresh,
      matching: find.byType(FilledButton),
    );
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    completer.complete(null);
    await tester.pumpAndSettle();
    expect(find.byType(GlassMotion), findsNothing);
    expect(find.text(l10n.onboardingImportBackup), findsOneWidget);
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
          .widget<Semantics>(
            find.byKey(const ValueKey('theme-choice-dark')),
          )
          .properties
          .selected,
      isTrue,
    );
    expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), isNull);
    await tapPrimary(tester, l10n.commonNext);
    expect(find.text(l10n.onboardingPreferencesTitle), findsOneWidget);
    await tapPrimary(tester, l10n.commonNext);
    expect(find.text(l10n.onboardingArchiveAccountsImported), findsOneWidget);
    await tapPrimary(tester, l10n.commonNext);
    expect(find.text(l10n.onboardingArchiveSettingsImported), findsNothing);
    expect(find.text(l10n.onboardingArchiveAccountsImported), findsNothing);
    expect(find.text(l10n.onboardingReadyDescription), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byKey(const ValueKey('guide-complete-art')), findsOneWidget);
    expect(finished.isCompleted, isFalse);
    expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), isNull);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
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
    expect(find.text(l10n.onboardingAppearanceTitle), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-choice-light')), findsOneWidget);
    await tapPrimary(tester, l10n.commonNext);
    expect(find.text(l10n.onboardingPreferencesTitle), findsOneWidget);
    await tapPrimary(tester, l10n.commonNext);
    expect(find.text(l10n.onboardingArchiveAccountsImported), findsOneWidget);
    await tapPrimary(tester, l10n.commonNext);
    expect(find.text(l10n.onboardingFinishSummary), findsNothing);
    expect(find.text(l10n.onboardingArchiveSettingsImported), findsNothing);
    expect(find.text(l10n.onboardingArchiveAccountsImported), findsNothing);
    await closePage(tester);
  });

  testWidgets(
    'settings JSON uses one picker and does not write before confirmation',
    (tester) async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      final original = {SettingBoxKey.themeMode: ThemeType.light.index};
      await GStorage.setting.putAll(original);
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: OnboardingPage(
            loadQr: false,
            pickBackup: () async => Uint8List.fromList(
              utf8.encode(
                jsonEncode({
                  GStorage.setting.name: {
                    SettingBoxKey.themeMode: ThemeType.dark.index,
                  },
                }),
              ),
            ),
            archiveImporter: (_, _) async =>
                fail('JSON must not use the ZIP importer'),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('guide-transfer')));
      // The underlying picker remains busy until its confirmation closes.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      expect(
        find.text(
          l10n.onboardingConfirmSettingsImport(l10n.onboardingSourceLocalFile),
        ),
        findsOneWidget,
      );
      expect(GStorage.setting.toMap(), original);
      await tester.tap(find.text(l10n.commonCancel));
      await tester.pumpAndSettle();
      expect(find.text(l10n.onboardingWelcomeTitle), findsOneWidget);
      expect(GStorage.setting.toMap(), original);
      await closePage(tester);
    },
  );

  testWidgets(
    'account-only JSON cannot replace settings with normalized defaults',
    (tester) async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      final original = {SettingBoxKey.themeMode: ThemeType.dark.index};
      await GStorage.setting.putAll(original);
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: OnboardingPage(
            loadQr: false,
            pickBackup: () async =>
                Uint8List.fromList(utf8.encode('{"123":{}}')),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('guide-transfer')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      expect(
        find.textContaining(l10n.onboardingErrorNoSettingsData),
        findsOneWidget,
      );
      expect(find.text(l10n.commonImport), findsNothing);
      expect(GStorage.setting.toMap(), original);
      await tester.tap(find.byTooltip(l10n.commonClose));
      await tester.pumpAndSettle();
      await closePage(tester);
    },
  );

  testWidgets('desktop guide is a popup over the previous screen', (
    tester,
  ) async {
    await tester.pumpWidget(
      AppMaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        initialRoute: '/',
        getPages: [
          GetPage<void>(
            name: '/',
            page: () => Scaffold(
              body: TextButton(
                onPressed: () => Get.toNamed<void>('/onboarding'),
                child: const Text('Open setup'),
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
    await tester.tap(find.text('Open setup'));
    await tester.pumpAndSettle();
    expect(find.text('Open setup'), findsOneWidget);
    final guide = tester.element(find.byType(OnboardingPage));
    expect(ModalRoute.of(guide), isA<OnboardingRoute>());
    await tester.tap(find.byKey(const ValueKey('guide-skip')));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingPage), findsNothing);
    expect(find.text('Open setup'), findsOneWidget);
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

    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip(l10n.onboardingImportHelp));
    await tester.tap(find.byTooltip(l10n.onboardingImportHelp));
    await tester.pumpAndSettle();

    expect(find.text(l10n.onboardingExportTitle), findsOneWidget);
    expect(find.text(l10n.onboardingDesktopExportPath), findsOneWidget);
    expect(find.text(l10n.onboardingImportHelpSettingsPath), findsOneWidget);
    expect(find.text(l10n.onboardingImportHelpLoginPath), findsOneWidget);
    expect(find.text(l10n.onboardingImportHelpExportHint), findsOneWidget);

    await tester.tap(find.byTooltip(l10n.commonClose));
    await tester.pumpAndSettle();
    expect(find.text(l10n.onboardingExportTitle), findsNothing);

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
            page: () => const OnboardingPage(loadQr: false),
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
    await tapPrimary(l10n.commonNext);
    await tapPrimary(l10n.commonNext);
    await tapPrimary(l10n.onboardingSkipSignIn);
    expect(Get.currentRoute, '/onboarding');
    expect(Get.previousRoute, '/settings');
    expect(find.byKey(const ValueKey('guide-continue')), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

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
