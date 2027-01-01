import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/lua/lua_manager.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/lua/workshop_catalog.dart';

WorkshopEntry _entry(String id, String category, {String sdk = '1.0.0'}) =>
    WorkshopEntry.fromJson({
      'id': id,
      'name': 'Title $id',
      'author': 'Author $id',
      'description': 'Details for $id',
      'category': category,
      'version': '1.0.0',
      'minSdk': sdk,
      'platforms': ['macos', 'ios', 'windows', 'android'],
      'permissions': ['video.read'],
      'sha256': '0' * 64,
      'commit': '1' * 40,
      'path': 'plugins/$id/1.0.0/main.lua',
      'changelog': 'Changes for $id',
    });

final class _SelectedFile extends PlatformFile {
  _SelectedFile(this.name, this.content);
  @override
  final String name;
  final String content;
  @override
  int? lengthSync() => null;
  @override
  Stream<Uint8List> readAsByteStream() async* {
    yield utf8.encode(content);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Picker extends FilePickerPlatform {
  PlatformFile? selected;
  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => selected;
}

void main() {
  final service = LuaService.instance;

  Future<void> open(
    WidgetTester tester, {
    double width = 820,
    bool mobile = false,
    WorkshopCatalog? catalog,
    Locale locale = const Locale('zh'),
  }) async {
    await tester.binding.setSurfaceSize(Size(width, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: Scaffold(
          body: LuaManager(mobile: mobile, catalog: catalog),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> click(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  group('workshop submission', () {
    final picker = _Picker();
    final messages = <String>[];
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final empty = WorkshopCatalog.forTesting(
      plugins: const [],
      categories: const {},
    );
    const upload = ValueKey('workshop-upload');
    const docs = ValueKey('workshop-docs');
    setUp(() {
      messages.clear();
      picker.selected = null;
      final previous = FilePickerPlatform.instance;
      FilePickerPlatform.instance = picker;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                messages.add(call.arguments['text'] as String);
              }
              return null;
            })
            ..setMockMethodCallHandler(channel, (call) async {
              messages.add(call.arguments['url'] as String);
              return true;
            });
      addTearDown(() {
        FilePickerPlatform.instance = previous;
        messenger
          ..setMockMethodCallHandler(SystemChannels.platform, null)
          ..setMockMethodCallHandler(channel, null);
      });
    });

    testWidgets(
      'desktop displays docs placeholder and confirms before copying',
      (tester) async {
        await open(tester, catalog: empty);
        expect(find.byKey(upload), findsNothing);
        await click(tester, find.byKey(const ValueKey('lua-workshop')));
        expect(find.text('Yuri Docs'), findsOneWidget);
        expect(tester.widget<TextButton>(find.byKey(docs)).onPressed, isNull);
        expect(find.textContaining('社区脚本由作者独立开发'), findsOneWidget);
        const fixture = 'test body, no executable script';
        picker.selected = _SelectedFile('PrivateName.lua', fixture);
        await click(tester, find.byKey(upload));
        expect(find.text('PrivateName.lua'), findsOneWidget);
        expect(messages, isEmpty);
        await click(tester, find.text('取消'));
        expect(messages, isEmpty);
        await click(tester, find.byKey(upload));
        await click(tester, find.text('复制并打开 GitHub'));
        expect(messages, [
          fixture,
          'https://github.com/sanshanhyo/yuri-plugin/issues/new?template=submit.yml',
        ]);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'narrow toolbar has accessible actions and rejects invalid selections',
      (tester) async {
        await open(tester, width: 320, mobile: true, catalog: empty);
        await click(tester, find.byKey(const ValueKey('lua-workshop')));
        expect(find.byTooltip('上传'), findsOneWidget);
        expect(tester.widget<IconButton>(find.byKey(docs)).onPressed, isNull);
        await click(tester, find.byKey(upload));
        expect(find.byType(AlertDialog), findsNothing);
        for (final bad in [
          _SelectedFile('not-lua.txt', 'text'),
          _SelectedFile('nul.lua', 'a\x00b'),
          _SelectedFile('fence.lua', 'a\n```\nb'),
          _SelectedFile('empty.lua', '   '),
          _SelectedFile('large.lua', 'a' * 65001),
        ]) {
          picker.selected = bad;
          await click(tester, find.byKey(upload));
          expect(find.byType(AlertDialog), findsNothing);
          expect(messages, isEmpty);
        }
        expect(
          tester.widget<SelectableText>(find.byType(SelectableText)).data,
          contains('65,000'),
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  testWidgets('empty manager has no bundled scripts and opens empty catalog', (
    tester,
  ) async {
    final catalog = WorkshopCatalog.forTesting(
      plugins: const [],
      categories: const {'tools': '工具'},
    );
    await open(tester, width: 320, mobile: true, catalog: catalog);
    expect(find.text('暂无已安装脚本'), findsOneWidget);
    expect(find.text('内置脚本'), findsNothing);
    await click(tester, find.byKey(const ValueKey('lua-workshop')));
    expect(find.text('暂无脚本'), findsOneWidget);
    expect(find.byTooltip('刷新'), findsOneWidget);
    await click(tester, find.byKey(const ValueKey('lua-installed')));
    expect(find.byKey(const ValueKey('lua-new')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'catalog filters by category and author, displays compatibility and permissions',
    (tester) async {
      final catalog = WorkshopCatalog.forTesting(
        plugins: [
          _entry('one', 'tools'),
          _entry('two', 'video', sdk: '99.0.0'),
        ],
        categories: const {'tools': '工具', 'video': '播放增强'},
        featured: const ['one'],
        offline: true,
      );
      await open(tester, width: 365, mobile: true, catalog: catalog);
      await click(tester, find.byKey(const ValueKey('lua-workshop')));
      expect(find.byTooltip('离线缓存'), findsOneWidget);
      await click(tester, find.text('精选'));
      expect(find.text('Title two'), findsNothing);
      await click(tester, find.text('全部'));
      await tester.enterText(
        find.byKey(const ValueKey('workshop-search')),
        'author TWO',
      );
      await tester.pumpAndSettle();
      expect(find.text('Title one'), findsNothing);
      await click(tester, find.text('Title two'));
      expect(find.text('SDK ≥ 99.0.0'), findsOneWidget);
      expect(find.text('读取视频信息'), findsOneWidget);
      expect(find.text('Changes for two'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '不兼容'))
            .onPressed,
        isNull,
      );
      await click(tester, find.text('关闭'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('new script starts empty and cancelling preserves script list', (
    tester,
  ) async {
    final total = service.scripts.length;
    await open(tester);
    await click(tester, find.byKey(const ValueKey('lua-new')));
    final field = find.byKey(const ValueKey('lua-source'));
    final input = tester.widget<TextField>(field);
    expect(input.readOnly, isFalse);
    expect(input.controller!.text, isEmpty);
    await tester.enterText(field, 'Draft');
    await click(tester, find.text('取消'));
    expect(find.text('放弃未保存的修改？'), findsOneWidget);
    await click(tester, find.text('放弃'));
    expect(field, findsNothing);
    expect(service.scripts.length, total);
  });

  group('preserved local scripts', () {
    late Directory temp;
    setUpAll(() async {
      temp = await Directory.systemTemp.createTemp('yuri-lua-manager-');
      final file = File('${temp.path}/lua/v1.json');
      await file.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'local': {
            'source': 'fixture',
            'manifest': {
              'api': 1,
              'id': 'local',
              'name': 'Local',
              'hooks': ['page', 'widget'],
            },
          },
          'extra': {
            'source': 'fixture2',
            'manifest': {
              'api': 1,
              'id': 'extra',
              'name': 'Extra',
              'hooks': ['player'],
              'permissions': ['video.read', 'player.control'],
              'options': [
                {
                  'key': 'speed',
                  'label': '倍率',
                  'min': 1,
                  'max': 3,
                  'step': 0.25,
                  'type': 'number',
                  'value': 1.5,
                },
                {'key': 'word', 'label': '标题关键词', 'type': 'text', 'value': 'a'},
              ],
            },
          },
        }),
      );
      await service.init(temp.path);
      await service.setEnabled('local', true);
    });
    tearDownAll(() => temp.delete(recursive: true));

    testWidgets(
      'phone routes widget placement through the layout editor only',
      (
        tester,
      ) async {
        await open(tester, width: 320, mobile: true);
        final menu = find.byKey(const ValueKey('lua-menu-local'));
        await click(tester, menu);
        expect(find.text('首页布局'), findsOneWidget);
        expect(find.text('侧边栏布局'), findsNothing);
        expect(find.text('添加到首页'), findsNothing);
        expect(find.text('导航栏布局'), findsOneWidget);
        await tester.tapAt(const Offset(4, 4));
        await tester.pumpAndSettle();
        await click(tester, find.text('Local'));
        expect(find.text('快捷键'), findsNothing);
        await click(tester, find.text('关闭'));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('narrow view retains pages and permission prompts', (
      tester,
    ) async {
      await open(tester, width: 365);
      expect(find.byKey(const ValueKey('lua-open-local')), findsOneWidget);
      final toggle = find.byKey(const ValueKey('lua-toggle-extra'));
      await click(tester, toggle);
      expect(find.text('读取视频信息'), findsOneWidget);
      expect(find.text('控制播放器'), findsOneWidget);
      await click(tester, find.text('取消'));
      expect(tester.widget<Switch>(toggle).value, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('same id as local does not allow overwrite', (tester) async {
      final catalog = WorkshopCatalog.forTesting(
        plugins: [_entry('local', 'tools')],
        categories: const {'tools': '工具'},
      );
      await open(tester, catalog: catalog);
      await click(tester, find.byKey(const ValueKey('lua-workshop')));
      await click(tester, find.text('Title local'));
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '本地 ID 冲突'))
            .onPressed,
        isNull,
      );
    });

    testWidgets('dynamic options retain text fields and bounded sliders', (
      tester,
    ) async {
      await open(tester);
      await click(tester, find.text('Extra'));
      expect(find.text('标题关键词'), findsOneWidget);
      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.value, 1.5);
      expect(slider.divisions, 8);
      expect(find.text('控制播放器'), findsOneWidget);
      await click(tester, find.text('取消'));
      expect(tester.takeException(), isNull);
    });
  });
}
