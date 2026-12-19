import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/sponsor_block_servers.dart';
import 'package:ex_piliplus/services/sponsor_block_catalog_service.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/setting_type.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/pages/sponsor_block/view.dart';
import 'package:ex_piliplus/pages/sponsor_block/server_list_page.dart';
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
  Future<void> Function(dynamic key)? beforePut;

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      valuesByKey.containsKey(key) ? valuesByKey[key] : defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async {
    final pending = beforePut?.call(key);
    if (pending != null) await pending;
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
  final failedHosts = <String>{};
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    options.path.contains('userInfo')
        ? jsonEncode({'viewCount': 0, 'minutesSaved': 0, 'segmentCount': 0})
        : failedHosts.contains(options.uri.host)
        ? 'unavailable'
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
  final adapter = _Adapter();
  setUpAll(() {
    GStorage.setting = box;
    GStorage.localCache = box;
    Request();
    Request.dio.httpClientAdapter = adapter;
    Get.testMode = true;
  });
  setUp(() {
    box.valuesByKey.clear();
    box.beforePut = null;
    adapter.failedHosts.clear();
  });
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

  testWidgets(
    'one server entry opens the list with measured per-server status',
    (
      tester,
    ) async {
      adapter.failedHosts.add('bsb.958008.xyz');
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
      expect(find.text('服务器或镜像地址'), findsOneWidget);
      expect(find.text('额外独立服务器'), findsNothing);
      expect(find.text('服务器状态'), findsNothing);
      await tester.tap(find.text('服务器或镜像地址'));
      await tester.pumpAndSettle();
      expect(find.byType(SponsorBlockServerListPage), findsOneWidget);
      expect(Pref.blockServers, SponsorBlockServers.builtIn);
      for (final server in SponsorBlockServers.builtIn) {
        final row = find.byKey(ValueKey('sponsor-block-server-$server'));
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        final text = tester.widget<Text>(
          find.descendant(of: row, matching: find.byType(Text)).first,
        );
        final span = text.textSpan! as TextSpan;
        final status = span.children!.last as TextSpan;
        if (server.contains('958008')) {
          expect(status.text, ' (超时)');
          expect(status.style!.color, Colors.red.shade700);
        } else {
          expect(status.text, matches(r'^ \(\d+ms\)$'));
          expect(status.style!.color, Colors.green.shade700);
        }
      }
      await tester.tap(find.byTooltip('刷新'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'server list validates, deduplicates, cancels and adds addresses',
    (
      tester,
    ) async {
      await tester.pumpWidget(
        const GetMaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SponsorBlockServerListPage(),
        ),
      );
      await tester.pumpAndSettle();
      final defaults = Pref.blockServers.toList();
      await tester.tap(find.byTooltip('添加'));
      await tester.pumpAndSettle();
      expect(find.text('添加服务器'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField),
        'https://private.example?token=secret',
      );
      await tester.tap(find.text('确定'));
      await tester.pump();
      expect(find.text('请输入完整的 HTTP 或 HTTPS 地址，勿包含账号、查询参数或片段'), findsOneWidget);
      expect(Pref.blockServers, defaults);
      await tester.enterText(
        find.byType(TextFormField),
        '  ${defaults.first}/  ',
      );
      await tester.tap(find.text('确定'));
      await tester.pump();
      expect(find.text('该服务器地址已添加'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField),
        '  https://extra.example/custom/  ',
      );
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(Pref.blockServers, [...defaults, 'https://extra.example/custom']);
      await tester.tap(find.byTooltip('添加'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField),
        'https://discarded.example',
      );
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(Pref.blockServers, [...defaults, 'https://extra.example/custom']);
    },
  );

  testWidgets(
    'remote updates retain local add/delete and explicit upload choice',
    (
      tester,
    ) async {
      final originalCatalog = SponsorBlockCatalogService.instance;
      var response = <String, Object?>{
        'version': 1,
        'timeout': 3000,
        'servers': [...SponsorBlockServers.builtIn, 'https://remote.example'],
      };
      final catalog = SponsorBlockCatalogService(
        fetch: (_) async => response,
        readCache: () => null,
        writeCache: (_) async {},
      );
      SponsorBlockCatalogService.instance = catalog;
      addTearDown(() {
        SponsorBlockCatalogService.instance = originalCatalog;
        catalog.dispose();
      });
      await tester.pumpWidget(
        const GetMaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SponsorBlockServerListPage(),
        ),
      );
      await catalog.refreshIfDue(force: true);
      await tester.pumpAndSettle();
      final allow = find.byTooltip('允许上传 https://remote.example');
      await tester.ensureVisible(allow);
      expect(allow, findsOneWidget);
      expect(
        Pref.blockWritableServers,
        isNot(contains('https://remote.example')),
      );
      await tester.tap(allow);
      await tester.pumpAndSettle();
      expect(Pref.blockWritableServers, contains('https://remote.example'));
      await tester.tap(find.byTooltip('停用上传 https://remote.example'));
      await tester.pumpAndSettle();
      expect(
        Pref.blockWritableServers,
        isNot(contains('https://remote.example')),
      );
      await tester.tap(find.byTooltip('删除 https://remote.example'));
      await tester.pumpAndSettle();
      expect(Pref.blockServers, isNot(contains('https://remote.example')));

      await tester.tap(find.byTooltip('添加'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField),
        'https://manual.example',
      );
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(Pref.blockWritableServers, contains('https://manual.example'));
      response = {
        'version': 1,
        'timeout': 3000,
        'servers': [
          ...SponsorBlockServers.builtIn,
          'https://remote.example',
          'https://next.example',
        ],
      };
      await catalog.refreshIfDue(force: true);
      await tester.pumpAndSettle();
      expect(
        Pref.blockServers,
        containsAll(['https://manual.example', 'https://next.example']),
      );
      expect(Pref.blockServers, isNot(contains('https://remote.example')));
      expect(
        Pref.blockWritableServers,
        isNot(contains('https://next.example')),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'catalog updates during an upload choice appear when saving completes',
    (
      tester,
    ) async {
      final originalCatalog = SponsorBlockCatalogService.instance;
      var servers = ['https://remote.example'];
      final catalog = SponsorBlockCatalogService(
        fetch: (_) async => {'version': 1, 'timeout': 3000, 'servers': servers},
        readCache: () => null,
        writeCache: (_) async {},
      );
      SponsorBlockCatalogService.instance = catalog;
      final pendingWrite = Completer<void>();
      addTearDown(() {
        if (!pendingWrite.isCompleted) pendingWrite.complete();
        box.beforePut = null;
        SponsorBlockCatalogService.instance = originalCatalog;
        catalog.dispose();
      });
      await catalog.refreshIfDue(force: true);
      await tester.pumpWidget(
        const GetMaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SponsorBlockServerListPage(),
        ),
      );
      await tester.pumpAndSettle();
      box.beforePut = (key) => key == SettingBoxKey.blockServerWritable
          ? pendingWrite.future
          : Future.value();
      final allow = find.byTooltip('允许上传 https://remote.example');
      await tester.ensureVisible(allow);
      await tester.tap(allow);
      await tester.pump();
      servers = ['https://remote.example', 'https://newer.example'];
      await catalog.refreshIfDue(force: true);
      await tester.pump();
      pendingWrite.complete();
      await tester.pumpAndSettle();
      expect(Pref.blockWritableServers, contains('https://remote.example'));
      expect(
        Pref.blockWritableServers,
        isNot(contains('https://newer.example')),
      );
      final row = find.byKey(
        const ValueKey('sponsor-block-server-https://newer.example'),
      );
      await tester.ensureVisible(row);
      expect(row, findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('built-ins can all be removed and explicitly restored', (
    tester,
  ) async {
    await tester.pumpWidget(
      const GetMaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SponsorBlockServerListPage(),
      ),
    );
    await tester.pumpAndSettle();
    for (final server in SponsorBlockServers.builtIn) {
      final remove = find.byTooltip('删除 $server');
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(Pref.blockServers, isNot(contains(server)));
    }
    expect(Pref.blockServers, isEmpty);
    expect(box.valuesByKey[SettingBoxKey.blockServers], isEmpty);
    expect(find.text('暂无服务器'), findsOneWidget);
    await tester.tap(find.text('恢复预置服务器'));
    await tester.pumpAndSettle();
    expect(Pref.blockServers, SponsorBlockServers.builtIn);
  });

  testWidgets('legacy custom source remains exclusive in the unified list', (
    tester,
  ) async {
    box.valuesByKey[SettingBoxKey.blockServer] = 'https://private.example';
    await tester.pumpWidget(
      const GetMaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SponsorBlockServerListPage(),
      ),
    );
    await tester.pumpAndSettle();
    expect(Pref.blockServers, ['https://private.example']);
    expect(find.textContaining('bsb.prts.cc'), findsNothing);
    expect(find.textContaining('bsb.yqu.moe'), findsNothing);
    await tester.tap(find.byTooltip('删除 https://private.example'));
    await tester.pumpAndSettle();
    expect(Pref.blockServers, isEmpty);
  });

  testWidgets(
    'server list and add dialog support narrow screens and large text',
    (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: const SponsorBlockServerListPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('添加'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'mirror.example');
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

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
