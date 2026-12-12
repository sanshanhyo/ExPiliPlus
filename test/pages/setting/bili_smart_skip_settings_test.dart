import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/setting_type.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/pages/sponsor_block/view.dart';
import 'package:ex_piliplus/utils/accounts/account_manager/account_mgr.dart';
import 'package:ex_piliplus/utils/settings_backup.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _SettingsBox implements Box<dynamic> {
  final valuesByKey = <dynamic, dynamic>{};
  final changes = StreamController<BoxEvent>.broadcast(sync: true);

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      valuesByKey.containsKey(key) ? valuesByKey[key] : defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async {
    valuesByKey[key] = value;
    changes.add(BoxEvent(key, value, false));
  }

  @override
  Stream<BoxEvent> watch({dynamic key}) =>
      changes.stream.where((event) => event.key == key);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Adapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    options.path.contains('userInfo')
        ? jsonEncode({'viewCount': 0, 'minutesSaved': 0, 'segmentCount': 0})
        : '100',
    200,
    headers: {
      Headers.contentTypeHeader: [
        options.path.contains('userInfo') ? 'application/json' : 'text/plain',
      ],
    },
  );

  @override
  void close({bool force = false}) {}
}

void main() {
  final box = _SettingsBox();
  setUpAll(() {
    GStorage.setting = box;
    GStorage.localCache = box;
    Request();
    Request.dio.httpClientAdapter = _Adapter();
    Get.testMode = true;
  });
  setUp(box.valuesByKey.clear);
  tearDownAll(box.changes.close);

  test('BiliSmartSkip defaults off independently of SponsorBlock', () {
    expect(Pref.enableBiliSmartSkip, isFalse);
    box.valuesByKey[SettingBoxKey.enableSponsorBlock] = true;
    expect(Pref.enableBiliSmartSkip, isFalse);
    for (final value in [null, 'true', 1, false]) {
      box.valuesByKey[SettingBoxKey.enableBiliSmartSkip] = value;
      expect(Pref.enableBiliSmartSkip, isFalse);
    }
    box.valuesByKey[SettingBoxKey.enableBiliSmartSkip] = true;
    box.valuesByKey[SettingBoxKey.enableSponsorBlock] = false;
    expect(Pref.enableBiliSmartSkip, isTrue);
    expect(Pref.enableSponsorBlock, isFalse);
  });

  test('backups retain opt-in and older backups restore disabled', () {
    for (final value in [false, true]) {
      final exported = SettingsBackup.prepareExPiliPlusForExport({
        SettingBoxKey.enableBiliSmartSkip: value,
      }, const {});
      final imported = SettingsBackup.prepareForImport(
        const {},
        exPiliPlus: exported,
      );
      expect(imported[SettingBoxKey.enableBiliSmartSkip], value);
    }
    expect(
      SettingsBackup.prepareForExport(
        const {},
      )[SettingBoxKey.enableBiliSmartSkip],
      isFalse,
    );
    expect(
      SettingsBackup.prepareForImport(
        const {},
      )[SettingBoxKey.enableBiliSmartSkip],
      isFalse,
    );
  });

  testWidgets('both settings sections share one live opt-in switch', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                for (final section in [
                  SettingType.exPiliPlusSetting,
                  SettingType.extraSetting,
                ])
                  section
                      .settings(context)
                      .whereType<SwitchModel>()
                      .singleWhere(
                        (entry) =>
                            entry.setKey == SettingBoxKey.enableBiliSmartSkip,
                      )
                      .widget,
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('BiliSmartSkip 本地识别'), findsNWidgets(2));
    expect(
      find.text('实验性功能，当你无法启动空降助手的时候可以一试'),
      findsNWidgets(2),
    );
    expect(tester.widgetList<Switch>(find.byType(Switch)).map((s) => s.value), [
      false,
      false,
    ]);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(Pref.enableBiliSmartSkip, isTrue);
    expect(Pref.enableSponsorBlock, isFalse);
    expect(tester.widgetList<Switch>(find.byType(Switch)).map((s) => s.value), [
      true,
      true,
    ]);
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(Pref.enableBiliSmartSkip, isFalse);
    expect(tester.widgetList<Switch>(find.byType(Switch)).map((s) => s.value), [
      false,
      false,
    ]);
  });

  testWidgets('SponsorBlock validates and saves a custom mirror URL', (
    tester,
  ) async {
    await tester.pumpWidget(
      const GetMaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SponsorBlockPage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('服务器或镜像地址'),
      450,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('服务器或镜像地址'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'mirror.example');
    await tester.tap(find.text('确定'));
    await tester.pump();
    expect(find.text('请输入完整的 HTTP 或 HTTPS 地址，勿包含账号、查询参数或片段'), findsOneWidget);
    expect(box.valuesByKey.containsKey(SettingBoxKey.blockServer), isFalse);
    const custom = 'https://mirror.example/sponsor';
    await tester.enterText(find.byType(TextFormField), '  $custom  ');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(Pref.blockServer, custom);
    expect(AccountManager.blockServer, custom);
    expect(box.valuesByKey[SettingBoxKey.blockServer], custom);
  });

  testWidgets('extra servers validate, deduplicate, cancel and reset', (
    tester,
  ) async {
    await tester.pumpWidget(
      const GetMaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SponsorBlockPage(),
      ),
    );
    await tester.pumpAndSettle();
    final entry = find.text('额外独立服务器');
    await tester.scrollUntilVisible(
      entry,
      450,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.textContaining('bsb.yqu.moe'), findsOneWidget);
    expect(find.textContaining('B 站登录信息'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField),
      'https://private.example?token=secret',
    );
    await tester.tap(find.text('确定'));
    await tester.pump();
    expect(find.text('请输入完整的 HTTP 或 HTTPS 地址，勿包含账号、查询参数或片段'), findsOneWidget);
    expect(Pref.blockExtraServers, isEmpty);
    await tester.enterText(
      find.byType(TextFormField),
      ' https://extra.example/ \nhttps://extra.example\nhttps://other.example/api-prefix',
    );
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(Pref.blockExtraServers, [
      'https://extra.example',
      'https://other.example/api-prefix',
    ]);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField),
      'https://discarded.example',
    );
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(Pref.blockExtraServers, hasLength(2));
    await tester.tap(entry);
    await tester.pumpAndSettle();
    await tester.tap(find.text('重置'));
    await tester.pumpAndSettle();
    expect(Pref.blockExtraServers, isEmpty);
    expect(find.text('未添加额外服务器'), findsOneWidget);
  });

  testWidgets('custom source display excludes built-in mirror destinations', (
    tester,
  ) async {
    box.valuesByKey[SettingBoxKey.blockServer] = 'https://private.example';
    await tester.pumpWidget(
      const GetMaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SponsorBlockPage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('额外独立服务器'),
      450,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('额外独立服务器'));
    await tester.pumpAndSettle();
    expect(find.text('https://private.example'), findsWidgets);
    expect(find.textContaining('bsb.prts.cc'), findsNothing);
    expect(find.textContaining('bsb.yqu.moe'), findsNothing);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
  });

  test(
    'mirror URLs allow paths and ports while rejecting malformed values',
    () {
      for (final value in [
        'https://bsb.mugendaimewtype.com/',
        'http://192.168.1.2:8080',
        'https://mirror.example/custom-prefix',
      ]) {
        expect(Pref.isValidBlockServer(value), isTrue, reason: value);
      }
      for (final value in [
        '',
        'mirror.example',
        'ftp://mirror.example',
        'https://user:password@mirror.example',
        'https://mirror.example?token=123',
        'https://mirror.example/#fragment',
        'https://mirror .example',
      ]) {
        expect(Pref.isValidBlockServer(value), isFalse, reason: value);
      }
    },
  );
}
