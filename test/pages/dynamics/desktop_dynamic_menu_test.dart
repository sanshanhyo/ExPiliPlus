import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/dynamic_panel.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _DefaultsBox implements Box<dynamic> {
  final entries = <dynamic, dynamic>{};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      entries[key] ?? defaultValue;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DynamicItemModel _post() => DynamicItemModel.fromJson({
  'id_str': '12345',
  'type': 'DYNAMIC_TYPE_WORD',
  'modules': {
    'module_author': {
      'mid': 200,
      'name': '动态作者',
      'type': 'AUTHOR_TYPE_NORMAL',
    },
    'module_dynamic': {
      'desc': {'text': '动态正文'},
    },
    'module_stat': {
      'forward': {'count': 0},
      'comment': {'count': 0},
      'like': {'count': 0, 'status': false},
    },
  },
});

void main() {
  final settings = _DefaultsBox();
  setUpAll(() {
    GStorage.setting = settings;
    GStorage.localCache = _DefaultsBox();
  });

  testWidgets('dynamic right click copies the post link', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    String? clipboard;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = call.arguments['text'] as String?;
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: DynamicPanel(desktopFeed: true, item: _post())),
      ),
    );
    await tester.tap(
      find.text('动态作者'),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('复制链接'));
    await tester.pumpAndSettle();
    expect(clipboard, 'https://t.bilibili.com/12345');
  });

  testWidgets('hide actions open without comment metadata', (tester) async {
    settings.entries[SettingBoxKey.enablePermanentDynamicBlock] = true;
    addTearDown(settings.entries.clear);
    var blocked = 0;
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        navigatorObservers: [FlutterSmartDialog.observer],
        builder: FlutterSmartDialog.init(),
        home: Scaffold(
          body: DynamicPanel(
            desktopFeed: true,
            item: _post(),
            onBlock: () => blocked++,
          ),
        ),
      ),
    );
    await tester.tap(
      find.text('动态作者'),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('更多'));
    await tester.pumpAndSettle();

    expect(find.text('临时屏蔽 动态作者 的动态'), findsOneWidget);
    expect(find.text('永久屏蔽 动态作者 的动态'), findsOneWidget);
    await tester.tap(find.text('临时屏蔽 动态作者 的动态'));
    await tester.pumpAndSettle();
    expect(blocked, 1);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
