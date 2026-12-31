import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/pages/lua/lua_manager.dart';
import 'package:yuri/services/lua/lua_examples.dart';
import 'package:yuri/services/lua/lua_service.dart';

void main() {
  final service = LuaService.instance;
  late Directory temp;

  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('yuri-lua-manager-');
    await service.init(temp.path);
  });
  tearDownAll(() => temp.delete(recursive: true));

  Future<void> open(
    WidgetTester tester, {
    double width = 820,
    bool mobile = false,
  }) async {
    await tester.binding.setSurfaceSize(Size(width, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(body: LuaManager(mobile: mobile)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> click(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('phone routes widget placement through the layout editor only', (
    tester,
  ) async {
    await open(tester, width: 320, mobile: true);
    final menu = find.byKey(const ValueKey('lua-menu-yuri.dice'));
    await click(tester, menu);
    expect(find.text('首页布局'), findsOneWidget);
    expect(find.text('侧边栏布局'), findsNothing);
    expect(find.text('添加到首页'), findsNothing);
    expect(find.text('导航栏布局'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    await click(tester, find.text('双骰探险'));
    expect(find.text('快捷键'), findsNothing);
    await click(tester, find.text('关闭'));
    expect(tester.takeException(), isNull);
  });

  test('forking a bundled script changes its identity, not the handlers', () {
    for (final script in luaExamples) {
      final copy = copyLuaExample(script.source);
      expect(copy, contains("id = 'local_"));
      expect(copy, contains("name = '${script.name} 副本'"));
      expect(copy, endsWith('${script.body}}\n'));
    }
  });

  testWidgets('narrow view retains pages and permission prompts', (
    tester,
  ) async {
    await open(tester, width: 365);
    expect(find.byKey(const ValueKey('lua-open-yuri.dice')), findsOneWidget);
    expect(find.byKey(const ValueKey('lua-open-yuri.cinema')), findsOneWidget);
    final toggle = find.byKey(const ValueKey('lua-toggle-yuri.replay'));
    await click(tester, toggle);
    expect(find.text('读取视频信息'), findsOneWidget);
    expect(find.text('控制播放器'), findsOneWidget);
    await click(tester, find.text('取消'));
    expect(tester.widget<Switch>(toggle).value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('new draft supports cancellation without writing a plugin', (
    tester,
  ) async {
    await open(tester);
    await click(tester, find.byKey(const ValueKey('lua-new')));
    final field = find.byKey(const ValueKey('lua-source'));
    final input = tester.widget<TextField>(field);
    expect(input.readOnly, isFalse);
    expect(input.controller!.text, contains("id = 'local_"));
    await tester.enterText(field, 'return {}');
    await click(tester, find.text('取消'));
    expect(find.text('放弃未保存的修改？'), findsOneWidget);
    await click(tester, find.text('放弃'));
    expect(field, findsNothing);
    expect(service.scripts.every((s) => s.builtIn), isTrue);
  });

  testWidgets(
    'built-ins are read-only, but their fork opens as an editable draft',
    (tester) async {
      await open(tester);
      final menu = find.byKey(const ValueKey('lua-menu-yuri.dice'));
      final field = find.byKey(const ValueKey('lua-source'));
      await click(tester, menu);
      await click(tester, find.text('查看源码'));
      expect(tester.widget<TextField>(field).readOnly, isTrue);
      await click(tester, find.byTooltip('关闭'));
      await click(tester, menu);
      await click(tester, find.text('创建副本'));
      final copy = tester.widget<TextField>(field);
      expect(copy.readOnly, isFalse);
      expect(copy.controller!.text, contains('双骰探险 副本'));
      await click(tester, find.text('取消'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'dynamic options render text fields and bounded numeric sliders',
    (tester) async {
      await open(tester);
      await click(tester, find.text('上课铃'));
      expect(find.text('标题关键词'), findsOneWidget);
      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.value, 1.5);
      expect(slider.divisions, 8);
      expect(find.text('控制播放器'), findsOneWidget);
      await click(tester, find.text('取消'));
      expect(tester.takeException(), isNull);
    },
  );
}
