import 'dart:async';
import 'dart:typed_data';

import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/common/theme/theme_type.dart';
import 'package:yuri/pages/onboarding/preferences.dart';
import 'package:yuri/pages/rcmd/widgets/desktop_feed_layout.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/services/ai_comment_filter_settings.dart';
import 'package:yuri/services/ojinjinnet_nano_model.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Model extends OjinjinNanoModel {
  _Model() : super(supported: true);
  bool ready = false;
  int downloads = 0;
  bool cancelled = false;
  // Create this in the widget test's fake clock zone, not in setUp.
  late final finished = Completer<bool>();

  @override
  bool get isAvailable => ready;

  @override
  double get progress => .5;

  @override
  Future<void> refresh({bool force = false}) async {}

  @override
  Future<void> download() async {
    downloads++;
    ready = await finished.future;
    notifyListeners();
  }

  @override
  void cancelDownload() => cancelled = true;
}

void main() {
  late _Model model;

  setUpAll(() async {
    GStorage.setting = await Hive.openBox<dynamic>(
      'guide',
      bytes: Uint8List(0),
    );
    GStorage.localCache = await Hive.openBox<dynamic>(
      'guideCache',
      bytes: Uint8List(0),
    );
  });
  setUp(() async {
    await GStorage.setting.clear();
    model = _Model();
  });
  tearDown(() {
    Get.reset();
    model.dispose();
  });
  tearDownAll(Hive.close);

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    double width = 500,
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: width,
              child: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: SingleChildScrollView(child: child),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final item = find.byKey(ValueKey(key));
    await tester.ensureVisible(item);
    await tester.tap(item);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'five entries preserve imported settings and use the same popup',
    (tester) async {
      await GStorage.setting.putAll({
        SettingBoxKey.enableBiliSmartSkip: true,
        SettingBoxKey.enableSponsorBlock: false,
        SettingBoxKey.recordSearchHistory: false,
        SettingBoxKey.enableShowDanmaku: false,
        SettingBoxKey.desktopHoverVideoPreview: false,
      });
      final before = GStorage.setting.toMap();
      await show(
        tester,
        OnboardingFeatures(model: model),
        width: 260,
        scale: 1.6,
      );
      expect(tester.takeException(), isNull);
      expect(GStorage.setting.toMap(), before);
      expect(model.downloads, 0);
      final keys = [
        'onboarding-sponsor',
        'onboarding-ai',
        'onboarding-shortcuts',
        'onboarding-antifraud',
        'onboarding-sync',
      ];
      final positions = keys
          .map((key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy)
          .toList();
      expect(positions, orderedEquals([...positions]..sort()));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('onboarding-sponsor')),
          matching: find.byType(Switch),
        ),
        findsNothing,
      );
      await tap(tester, 'onboarding-sponsor');
      expect(find.byKey(const ValueKey('guide-popup')), findsOneWidget);
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(find.text(l10n.sponsorBlockMinimumDuration), findsOneWidget);
      await tester.tap(find.byTooltip(l10n.commonClose));
      await tester.pumpAndSettle();
      expect(Pref.enableSponsorBlock, isFalse);
      expect(Pref.enableBiliSmartSkip, isTrue);
      await tap(tester, 'onboarding-shortcuts');
      expect(find.byKey(const ValueKey('guide-popup')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('desktop-shortcut-edit-focusSearch')),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip(l10n.commonClose));
      await tester.pumpAndSettle();
      await tap(tester, 'onboarding-antifraud');
      expect(Pref.enableCommAntifraud, isTrue);
      expect(Pref.recordSearchHistory, isFalse);
      expect(Pref.enableShowDanmaku, isFalse);
    },
  );

  testWidgets('feature cards keep only the project credits at rest', (
    tester,
  ) async {
    await show(tester, OnboardingFeatures(model: model));
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    List<String?> labels(String key) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(ValueKey('onboarding-$key')),
            matching: find.byType(Text),
          ),
        )
        .map((text) => text.data)
        .toList();
    expect(labels('sponsor'), [l10n.settingsSponsorBlock]);
    expect(labels('shortcuts'), [l10n.desktopSettingsShortcutsCategory]);
    expect(labels('sync'), [l10n.syncPlayTitle, l10n.onboardingSyncCredit]);
    expect(l10n.onboardingSyncCredit, contains('sky1wu / Bili-SyncPlay'));
    expect(l10n.onboardingAiCredit, contains('LiJiaHua1024 / OjinjinNet'));
    expect(labels('ai'), [l10n.onboardingAiTitle, l10n.onboardingAiCredit]);
    await tap(tester, 'onboarding-ai-request');
    expect(labels('ai'), contains(l10n.aiCommentFilterDownloading));
    model.finished.complete(true);
    await tester.pumpAndSettle();
    expect(labels('ai'), [l10n.onboardingAiTitle, l10n.onboardingAiCredit]);
  });

  testWidgets(
    'one click downloads without blocking other features and enables after leaving',
    (tester) async {
      await show(tester, OnboardingFeatures(model: model));
      await tap(tester, 'onboarding-ai-request');
      expect(model.downloads, 1);
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byKey(const ValueKey('onboarding-ai-ring')),
            )
            .value,
        .5,
      );
      expect(AiCommentFilterSettings.enabled, isFalse);
      await tap(tester, 'onboarding-antifraud');
      expect(Pref.enableCommAntifraud, isTrue);
      await show(tester, const SizedBox.shrink());
      await show(tester, OnboardingFeatures(model: model));
      expect(find.byKey(const ValueKey('onboarding-ai-ring')), findsOneWidget);
      expect(model.downloads, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      model.finished.complete(true);
      await tester.pumpAndSettle();
      expect(AiCommentFilterSettings.enabled, isTrue);
    },
  );

  testWidgets('cancelling prevents a late completion from enabling AI', (
    tester,
  ) async {
    await show(tester, OnboardingFeatures(model: model));
    await tap(tester, 'onboarding-ai-request');
    await tap(tester, 'onboarding-ai-cancel');
    model.finished.complete(true);
    await tester.pumpAndSettle();
    expect(model.cancelled, isTrue);
    expect(AiCommentFilterSettings.enabled, isFalse);
  });

  testWidgets('failed verification offers retry without enabling filtering', (
    tester,
  ) async {
    await show(tester, OnboardingFeatures(model: model));
    await tap(tester, 'onboarding-ai-request');
    model.finished.complete(false);
    await tester.pumpAndSettle();
    expect(AiCommentFilterSettings.enabled, isFalse);
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
    await tap(tester, 'onboarding-ai-request');
    expect(model.downloads, 2);
    expect(AiCommentFilterSettings.enabled, isFalse);
  });

  testWidgets('a verified installed model never downloads again', (
    tester,
  ) async {
    model.ready = true;
    await show(tester, OnboardingFeatures(model: model));
    await tap(tester, 'onboarding-ai-request');
    expect(model.downloads, 0);
    expect(AiCommentFilterSettings.enabled, isTrue);
    await tap(tester, 'onboarding-ai');
    expect(find.byKey(const ValueKey('guide-popup')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-comment-enable')), findsOneWidget);
  });

  testWidgets(
    'desktop appearance delegates density to the active home layout',
    (tester) async {
      await GStorage.setting.putAll({
        SettingBoxKey.themeMode: ThemeType.dark.index,
        SettingBoxKey.appFontWeight: 6,
        SettingBoxKey.defaultTextScale: 1.35,
        DesktopFeedLayout.preferenceKey: DesktopFeedDensity.standard.cardWidth,
      });
      StudioLayout.attach(GStorage.setting);
      DesktopFeedLayout.instance.reload();
      await show(tester, const OnboardingAppearance(), width: 260, scale: 1.6);
      expect(tester.takeException(), isNull);
      expect(
        tester
            .widget<Semantics>(find.byKey(const ValueKey('theme-choice-dark')))
            .properties
            .selected,
        isTrue,
      );
      expect(find.text('135%'), findsOneWidget);
      expect(find.text('700'), findsOneWidget);
      expect(find.text('Dense'), findsNothing);
      final item = find.byKey(const ValueKey('onboarding-home-layout'));
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('studio-canvas-home')), findsOneWidget);
      final size = find.byKey(const ValueKey('studio-size'));
      expect(tester.widget<Slider>(size).value, 270);
      await tester.drag(size, const Offset(40, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(GStorage.setting.get(StudioLayout.storageKey), isNull);
      expect(DesktopFeedLayout.instance.value, 270);
      await tester.tap(item);
      await tester.pumpAndSettle();
      await tester.drag(size, const Offset(40, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      StudioLayout.attach(GStorage.setting);
      expect(DesktopFeedLayout.instance.value, greaterThan(270));
      expect(GStorage.setting.get(DesktopFeedLayout.preferenceKey), 270);
      expect(Pref.themeType, ThemeType.dark);
      expect(tester.takeException(), isNull);
    },
  );
}
