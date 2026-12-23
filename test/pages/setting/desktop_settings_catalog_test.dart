import 'dart:io';
import 'dart:typed_data';

import 'package:ex_piliplus/common/widgets/floating_notice.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_setting_content.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_setting_previews.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_settings_catalog.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/pages/setting/models/follow_wheel_setting.dart';
import 'package:ex_piliplus/utils/settings_import_schema.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory directory;
  late BuildContext settingsContext;
  late DesktopSettingsCatalog catalog;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('desktop-settings-test-');
    appSupportDirPath = directory.path;
    downloadPath = defDownloadPath;
    Hive.init(directory.path);
    // Use Hive's in-memory backend so a widget callback can complete its
    // real box transaction while Flutter's fake clock advances.
    final emptyBox = Uint8List(0);
    GStorage.setting = await Hive.openBox<dynamic>('setting', bytes: emptyBox);
    GStorage.video = await Hive.openBox<dynamic>('video', bytes: emptyBox);
    GStorage.localCache = await Hive.openBox<dynamic>(
      'localCache',
      bytes: emptyBox,
    );
    Accounts.account = await Hive.openBox<LoginAccount>(
      'account',
      bytes: emptyBox,
    );
    await GStorage.setting.put(SettingBoxKey.horizontalScreen, false);
  });

  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  Future<void> openCatalog(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    DesktopSettingsCategoryId? showCategory,
  }) async {
    await tester.pumpWidget(
      GetMaterialApp(
        locale: locale,
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              settingsContext = context;
              catalog = DesktopSettingsCatalog.of(context);
              if (showCategory == null) return const SizedBox();
              return SingleChildScrollView(
                child: DesktopSettingContent(
                  category: catalog.categories.singleWhere(
                    (category) => category.id == showCategory,
                  ),
                  rowKey: ValueKey.new,
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  DesktopSettingsEntry entry(String id) => catalog.categories
      .expand((category) => category.sections)
      .expand((section) => section.entries)
      .singleWhere((item) => item.id == id);

  Future<void> confirmCategoryRestore(WidgetTester tester) async {
    final restore = find.text('Restore defaults in this category');
    await tester.ensureVisible(restore);
    await tester.tap(restore);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reset'));
    // Do not settle the entire four-second notification countdown.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
  }

  testWidgets(
    'mobile directory preserves groups, search and platform boundaries',
    (tester) async {
      await openCatalog(tester, locale: const Locale('zh'));
      catalog = DesktopSettingsCatalog.mobile(settingsContext);
      expect(
        catalog.categories.map((c) => c.id),
        DesktopSettingsCategoryId.values,
      );
      expect(catalog.unassignedLegacyIds, isEmpty);
      final ids = catalog.categories
          .expand((c) => c.sections)
          .expand((s) => s.entries)
          .map((e) => e.id)
          .toList();
      expect(ids.toSet().length, ids.length);
      expect(
        ids,
        containsAll([
          'offline',
          'switchAccount',
          'clearCache',
          'webdav',
          SettingBoxKey.mobileGlass,
          'defaultVideoQaCellular',
          'fullScreenMode',
        ]),
      );
      expect(ids, isNot(contains(SettingBoxKey.desktopHoverVideoPreview)));
      expect(ids, isNot(contains(SettingBoxKey.keyboardControl)));
      expect(
        catalog.search('清晰度').first.category.id,
        DesktopSettingsCategoryId.playback,
      );
      expect(
        catalog.search('毛玻璃').first.category.id,
        DesktopSettingsCategoryId.appearance,
      );
      expect(
        catalog.search('手势与操作').first.category.id,
        DesktopSettingsCategoryId.shortcuts,
      );
    },
  );

  testWidgets('follow wheel is mobile-only, searchable and restorable', (
    tester,
  ) async {
    await openCatalog(tester, locale: const Locale('zh'));
    const key = SettingBoxKey.followWheelAuthors;
    expect(catalog.search('关注页轮盘'), isEmpty);
    catalog = DesktopSettingsCatalog.mobile(settingsContext);
    final item = entry(key);
    expect(item.title, '关注页轮盘');
    expect(catalog.search('关注分组').any((m) => m.entry.id == key), isTrue);
    expect(
      catalog.search('关注的 UP 主').first.category.id,
      DesktopSettingsCategoryId.shortcuts,
    );
    final model = item.model! as PopupModel<FollowWheelMode>;
    expect(model.value(), FollowWheelMode.groups);
    expect(model.labelFor(model.value()), '关注分组');
    model.select(FollowWheelMode.creators, () {});
    await tester.pumpAndSettle();
    expect(Pref.followWheelAuthors, isTrue);
    expect(model.labelFor(model.value()), '关注的 UP 主');
    expect(item.isModified, isTrue);
    SettingsImportSchema.validateSettings({key: true});
    expect(
      () => SettingsImportSchema.validateSettings({key: 1}),
      throwsFormatException,
    );
    await item.restoreDefault(settingsContext);
    expect(Pref.followWheelAuthors, isFalse);
    expect(item.isModified, isFalse);
  });

  testWidgets(
    'desktop preferences have unique entries in explicit categories',
    (
      tester,
    ) async {
      await openCatalog(tester);
      expect(
        catalog.categories.map((category) => category.id),
        DesktopSettingsCategoryId.values,
      );
      expect(catalog.unassignedLegacyIds, isEmpty);
      final ids = catalog.categories
          .expand((category) => category.sections)
          .expand((section) => section.entries)
          .map((entry) => entry.id)
          .toList();
      expect(ids.toSet().length, ids.length);
      expect(ids.length, greaterThan(130));
      expect(
        ids,
        containsAll([
          SettingBoxKey.desktopSidebarShortcuts,
          'desktopRecommendCardWidth',
          'desktopSearchCardDensity',
          'prediction',
          'webdav',
          SettingBoxKey.desktopDynamicsReadingMemory,
          SettingBoxKey.showDesktopDynamicsFollowRail,
          SettingBoxKey.desktopDynamicsRailCollapsed,
          SettingBoxKey.desktopHoverVideoPreview,
          SettingBoxKey.desktopCoverWatchProgress,
          SettingBoxKey.enableSlideVolumeBrightness,
          SettingBoxKey.enableSlideFS,
          SettingBoxKey.enableSponsorBlock,
          SettingBoxKey.enableBiliSmartSkip,
          'biliSmartSkipDetails',
          'aiCommentFilter',
          'replyFollowedUploaderFilter',
          SettingBoxKey.minUpFollowerCountForRecommend,
        ]),
      );
      expect(ids, isNot(contains(SettingBoxKey.showDesktopWatchLaterShortcut)));
      expect(ids, isNot(contains(SettingBoxKey.feedBackEnable)));
      expect(ids, isNot(contains(SettingBoxKey.horizontalScreen)));
    },
  );

  testWidgets(
    'sidebar shortcuts can all be hidden and saved without restarting',
    (tester) async {
      const key = SettingBoxKey.desktopSidebarShortcuts;
      addTearDown(() => GStorage.setting.delete(key));
      var changes = 0;
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: desktopSettingPreference(
              id: key,
              title: 'Sidebar shortcuts',
              onChanged: () => changes++,
              onRestart: () => fail('Shortcuts should update immediately'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Switch), findsNWidgets(5));
      for (final label in ['Watch later', 'Messages', 'Downloads']) {
        final row = find.widgetWithText(ListTile, label);
        await tester.tap(
          find.descendant(of: row, matching: find.byType(Switch)),
        );
        await tester.pumpAndSettle();
        if (label == 'Messages') expect(GStorage.setting.get(key), isEmpty);
      }
      expect(GStorage.setting.get(key), [4]);
      expect(changes, 3);
    },
  );

  testWidgets('trending carousel defaults off and can be reset', (
    tester,
  ) async {
    const key = SettingBoxKey.desktopShowHotBanner;
    await openCatalog(tester, locale: const Locale('zh'));
    expect(catalog.search('热门轮播').single.entry.id, key);
    expect(Pref.desktopShowHotBanner, isFalse);
    expect(entry(key).requiresRestart, isFalse);
    await GStorage.setting.put(key, true);
    expect(Pref.desktopShowHotBanner, isTrue);
    expect(entry(key).isModified, isTrue);
    await entry(key).reset!.restore(settingsContext);
    expect(Pref.desktopShowHotBanner, isFalse);
    expect(entry(key).isModified, isFalse);
  });

  testWidgets('search finds localized aliases and keeps category paths', (
    tester,
  ) async {
    await openCatalog(tester, locale: const Locale('zh'));
    final findPip = catalog.search('小窗');
    expect(
      findPip.any(
        (result) =>
            result.entry.id == 'shortcut.pictureInPicture' &&
            result.category.id == DesktopSettingsCategoryId.shortcuts,
      ),
      isTrue,
    );
    final findSync = catalog.search('云同步');
    expect(
      findSync.any(
        (result) =>
            result.entry.id == 'webdav' &&
            result.category.id == DesktopSettingsCategoryId.sync,
      ),
      isTrue,
    );
    expect(catalog.search('   '), isEmpty);
  });

  testWidgets(
    'category restore keeps custom rules, lists, and downloaded data paths',
    (tester) async {
      final protectedPreferences = <String, Object>{
        SettingBoxKey.replyMinLevel: 4,
        SettingBoxKey.replyUidLengthLimit: 8,
        SettingBoxKey.replyUsernameFilterList: 'test.user',
        SettingBoxKey.blockReplyAtCount: 3,
        SettingBoxKey.banWordForReply: 'reply-rule',
        SettingBoxKey.banWordForDyn: 'dynamics-rule',
        SettingBoxKey.banWordForRecommend: 'recommendation-rule',
        SettingBoxKey.banWordForZone: 'category-rule',
        SettingBoxKey.minDurationForRcmd: 90,
        SettingBoxKey.minPlayForRcmd: 100,
        SettingBoxKey.minLikeRatioForRecommend: 2,
        SettingBoxKey.downloadPath: '/saved-downloads',
      };
      await tester.runAsync(() async {
        await GStorage.setting.putAll({
          ...protectedPreferences,
          SettingBoxKey.replyLengthLimit: 20,
        });
        await GStorage.localCache.putAll({
          LocalCacheKey.dynamicBannedMids: {123},
          LocalCacheKey.commentPlusOneUpMids: {456},
        });
        ReplyItemGrpc.replyLengthLimit = 20;
      });
      await openCatalog(
        tester,
        showCategory: DesktopSettingsCategoryId.comments,
      );

      for (final key in protectedPreferences.keys) {
        expect(entry(key).canRestoreDefault, isFalse, reason: key);
      }
      expect(entry('dynamicBlockedUps').canRestoreDefault, isFalse);
      await confirmCategoryRestore(tester);

      expect(entry('replyLengthLimit').isModified, isFalse);
      expect(ReplyItemGrpc.replyLengthLimit, 6);
      expect(GStorage.localCache.get(LocalCacheKey.dynamicBannedMids), {123});
      expect(GStorage.localCache.get(LocalCacheKey.commentPlusOneUpMids), {
        456,
      });
      for (final MapEntry(:key, :value) in protectedPreferences.entries) {
        expect(GStorage.setting.get(key), value, reason: key);
      }
    },
  );

  testWidgets('restoring the cache limit requires a restart', (tester) async {
    await tester.runAsync(
      () => GStorage.setting.put(SettingBoxKey.maxCacheSize, 64 * 1024 * 1024),
    );
    await openCatalog(
      tester,
      showCategory: DesktopSettingsCategoryId.downloads,
    );
    final limit = entry(SettingBoxKey.maxCacheSize);
    expect(limit.requiresRestart, isTrue);
    expect(limit.isModified, isTrue);
    await confirmCategoryRestore(tester);
    expect(limit.isModified, isFalse);
    expect(find.byType(FloatingNotice), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('restart notice uses the root overlay and expires', (
    tester,
  ) async {
    await openCatalog(tester);
    showDesktopSettingsRestartNotice(settingsContext);
    showDesktopSettingsRestartNotice(settingsContext);
    await tester.pump();
    expect(find.byType(FloatingNotice), findsOneWidget);
    final box = tester.getRect(find.byType(FloatingNotice));
    expect(box.right, greaterThan(780));
    expect(box.bottom, greaterThan(550));
    await tester.pump(const Duration(seconds: 5));
    expect(find.byType(FloatingNotice), findsNothing);
  });
}
