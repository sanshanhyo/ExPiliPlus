import 'dart:io';
import 'dart:typed_data';

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/pages/setting/view.dart';
import 'package:ex_piliplus/pages/setting/common_setting.dart';
import 'package:ex_piliplus/pages/setting/models/comment_author_filter_settings.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/models/common/setting_type.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory tempDirectory;

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'expiliplus-setting-view-test-',
    );
    appSupportDirPath = tempDirectory.path;
    Hive.init(tempDirectory.path);
    GStorage.setting = await Hive.openBox<dynamic>(
      'setting',
      bytes: Uint8List(0),
    );
    GStorage.video = await Hive.openBox<dynamic>('video');
    GStorage.localCache = await Hive.openBox<dynamic>('localCache');
    Accounts.account = await Hive.openBox<LoginAccount>('account');
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDirectory.delete(recursive: true);
  });

  testWidgets('home search switches share persisted state across sections', (
    tester,
  ) async {
    await tester.runAsync(
      () => GStorage.setting.delete(SettingBoxKey.showHomeSearchButton),
    );
    expect(Pref.showHomeSearchButton, isFalse);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            final switches =
                [
                  SettingType.styleSetting,
                  SettingType.exPiliPlusSetting,
                ].map(
                  (type) => type
                      .settings(context)
                      .whereType<SwitchModel>()
                      .singleWhere(
                        (setting) =>
                            setting.setKey ==
                            SettingBoxKey.showHomeSearchButton,
                      ),
                );
            return Scaffold(
              body: Column(
                children: switches.map((setting) {
                  expect(setting.effectiveTitle, '主页添加搜索按钮');
                  expect(setting.defaultVal, isFalse);
                  expect(setting.needReboot, isFalse);
                  return setting.widget;
                }).toList(),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    void expectSwitches(bool value) {
      expect(find.byType(Switch), findsNWidgets(2));
      expect(
        tester
            .widgetList<Switch>(find.byType(Switch))
            .map((item) => item.value),
        everyElement(value),
      );
    }

    expectSwitches(false);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(Pref.showHomeSearchButton, isTrue);
    expectSwitches(true);

    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(Pref.showHomeSearchButton, isFalse);
    expectSwitches(false);

    await tester.runAsync(
      () => GStorage.setting.put(SettingBoxKey.showHomeSearchButton, true),
    );
    await tester.pumpAndSettle();
    expectSwitches(true);
    await tester.runAsync(
      () => GStorage.setting.delete(SettingBoxKey.showHomeSearchButton),
    );
    await tester.pumpAndSettle();
    expectSwitches(false);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ExPiliPlus settings expose AI and keep requested order', (
    tester,
  ) async {
    late List<String> featureTitles;
    late List<String> replyTitles;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            featureTitles = SettingType.exPiliPlusSetting
                .settings(context)
                .map((setting) => setting.effectiveTitle)
                .toList();
            replyTitles = SettingType.replySetting
                .settings(context)
                .map((setting) => setting.effectiveTitle)
                .toList();
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(featureTitles, [
      '应用语言',
      'BiliSmartSkip 本地识别',
      '屏蔽 AI 评论',
      'Bili-SyncPlay',
      '预测广场',
      '应用字体',
      '应用字体字重',
      '启用永久动态屏蔽',
      '动态屏蔽 UP 名单',
      '评论 +1',
      '+1 功能 UP 主管理',
      '推荐流设定最低 UP 粉丝数',
      '按用户等级屏蔽评论',
      '用户名屏蔽词',
      '按 UID 长度屏蔽评论',
      '按作者关注的 UP 主过滤评论',
      'UP 主页显示随机播放按钮',
      '自动点赞视频',
      '启用 GIF 截取按钮',
      '主页添加搜索按钮',
      '数据统计',
      '重新打开欢迎引导',
      '自定义主题色',
    ]);
    expect(replyTitles.first, '屏蔽 AI 评论');
  });

  testWidgets('both setting sections share author comment filters', (
    tester,
  ) async {
    await tester.runAsync(
      () => GStorage.setting.putAll({
        SettingBoxKey.replyUsernameFilter: false,
        SettingBoxKey.replyUsernameFilterList: '4|test.user',
        SettingBoxKey.replyUidLengthLimit: 8,
        SettingBoxKey.replyMinLevel: 3,
      }),
    );
    late List<List<SettingsModel>> sections;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            sections = [
              SettingType.replySetting.settings(context),
              SettingType.exPiliPlusSetting.settings(context),
            ];
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(GStorage.setting.get(SettingBoxKey.replyUsernameFilter), isFalse);
    expect(Pref.replyUsernameFilterList, '4|test.user');
    expect(Pref.replyUidLengthLimit, 8);
    expect(Pref.replyMinLevel, 3);
    for (final settings in sections) {
      expect(
        settings.whereType<NormalModel>().map((entry) => entry.desktopId),
        contains('replyFollowedUploaderFilter'),
      );
      expect(
        settings.whereType<SwitchModel>().where(
          (setting) => setting.setKey == SettingBoxKey.replyUsernameFilter,
        ),
        isEmpty,
      );
      expect(
        settings
            .singleWhere(
              (setting) => setting.effectiveTitle == '按用户等级屏蔽评论',
            )
            .effectiveSubtitle,
        '隐藏低于 3 级的用户评论',
      );
      expect(
        settings
            .singleWhere(
              (setting) => setting.effectiveTitle == '用户名屏蔽词',
            )
            .effectiveSubtitle,
        '4|test.user',
      );
      expect(
        settings
            .singleWhere(
              (setting) => setting.effectiveTitle == '按 UID 长度屏蔽评论',
            )
            .effectiveSubtitle,
        '隐藏 UID 长度大于 8 位的用户评论',
      );
    }
    await tester.runAsync(
      () => GStorage.setting.deleteAll([
        SettingBoxKey.replyUsernameFilter,
        SettingBoxKey.replyUsernameFilterList,
        SettingBoxKey.replyUidLengthLimit,
        SettingBoxKey.replyMinLevel,
      ]),
    );
  });

  testWidgets('minimum level selection persists and can be disabled', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                commentAuthorFilterSettings(context).first.widget,
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(Pref.replyMinLevel, 0);

    await tester.tap(find.text('按用户等级屏蔽评论'));
    await tester.pumpAndSettle();
    expect(find.byType(ChoiceChip), findsNWidgets(7));
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '禁用')).selected,
      isTrue,
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.widgetWithText(ChoiceChip, 'LV3'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();
    expect(Pref.replyMinLevel, 3);
    expect(ReplyGrpc.replyMinLevel, 3);
    expect(find.text('隐藏低于 3 级的用户评论'), findsOneWidget);

    await tester.tap(find.text('按用户等级屏蔽评论'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'LV3'))
          .selected,
      isTrue,
    );
    await tester.tap(find.widgetWithText(ChoiceChip, '禁用'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();
    expect(Pref.replyMinLevel, 0);
    expect(ReplyGrpc.replyMinLevel, 0);
    await tester.runAsync(() => GStorage.setting.flush());
  });

  for (final value in <dynamic>[-1, 0, 4, 8, true, false, 'bad', 99]) {
    testWidgets('ExPiliPlus settings render with saved font weight $value', (
      tester,
    ) async {
      await tester.runAsync(
        () => GStorage.setting.put(SettingBoxKey.appFontWeight, value),
      );
      expect(
        Pref.appFontWeight,
        value is int && value >= -1 && value <= 8 ? value : -1,
      );
      // Reading legacy values must not silently rewrite user storage.
      expect(GStorage.setting.get(SettingBoxKey.appFontWeight), value);
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: ThemeData.dark(),
          home: const CommonSetting(settingType: SettingType.exPiliPlusSetting),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -1200));
      await tester.pumpAndSettle();
      expect(find.byType(ErrorWidget), findsNothing);
      expect(tester.takeException(), isNull);
      expect(GStorage.setting.get(SettingBoxKey.appFontWeight), value);
    });
  }

  testWidgets('desktop settings body paints below short ExPiliPlus list', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeData.light(),
        darkTheme: ThemeData.dark(),
        themeMode: ThemeMode.dark,
        home: const SettingPage(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('ExPiliPlus 设置'));
    await tester.pumpAndSettle();

    final body = find.byKey(const ValueKey('settings-body-background'));
    expect(body, findsOneWidget);
    final bodySize = tester.getSize(body);
    expect(bodySize.height, 744);
    expect(bodySize.width, greaterThan(0));
  });
}
