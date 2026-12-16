import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/setting/pages/ai_comment_filter.dart';
import 'package:ex_piliplus/services/ai_comment_filter_settings.dart';
import 'package:ex_piliplus/services/ojinjinnet_nano_model.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _FakeModel extends OjinjinNanoModel {
  bool available = false;
  bool downloading = false;
  double? downloadProgress;
  int downloads = 0;
  int cancels = 0;

  @override
  bool get isSupported => true;

  @override
  bool get isAvailable => available;

  @override
  bool get isDownloading => downloading;

  @override
  double? get progress => downloadProgress;

  @override
  Future<void> refresh({bool force = false}) async {}

  @override
  Future<void> download() async {
    downloads++;
    downloading = true;
    downloadProgress = 0.5;
    notifyListeners();
  }

  @override
  void cancelDownload() {
    cancels++;
    downloading = false;
    notifyListeners();
  }

  void finishDownload() {
    available = true;
    downloading = false;
    notifyListeners();
  }
}

void main() {
  late _FakeModel model;
  late ValueNotifier<int> count;

  setUpAll(() async {
    GStorage.setting = await Hive.openBox<dynamic>(
      'ai-comment-ui-settings',
      bytes: Uint8List(0),
    );
  });

  setUp(() async {
    await GStorage.setting.clear();
    model = _FakeModel();
    count = ValueNotifier(0);
  });

  tearDown(() {
    model.dispose();
    count.dispose();
  });

  tearDownAll(() async {
    await GStorage.setting.close();
  });

  Future<void> showPage(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AiCommentFilterPage(model: model, hiddenCount: count),
      ),
    );
    await tester.pump();
  }

  testWidgets('settings have five ordered rows and safe defaults', (
    tester,
  ) async {
    await showPage(tester);
    final rows = [
      'ai-comment-model-download',
      'ai-comment-enable',
      'ai-comment-threshold',
      'ai-comment-scan-replies',
      'ai-comment-hidden-count',
    ];
    final y = rows
        .map((key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy)
        .toList();
    expect(y, orderedEquals([...y]..sort()));
    expect(find.text('屏蔽 AI 评论'), findsOneWidget);
    expect(find.text('0.50'), findsOneWidget);
    final enable = tester.widget<SwitchListTile>(
      find.byKey(const ValueKey('ai-comment-enable')),
    );
    expect(enable.value, isFalse);
    expect(enable.onChanged, isNull);
    final replies = tester.widget<SwitchListTile>(
      find.byKey(const ValueKey('ai-comment-scan-replies')),
    );
    expect(replies.value, isTrue);
  });

  testWidgets(
    'download progress can cancel and verified model enables switch',
    (
      tester,
    ) async {
      await showPage(tester);
      await tester.tap(find.byKey(const ValueKey('ai-comment-model-download')));
      await tester.pump();
      expect(model.downloads, 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byTooltip('取消'));
      await tester.pump();
      expect(model.cancels, 1);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      model.finishDownload();
      await tester.pump();
      expect(find.text('Nano 模型已下载'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('ai-comment-enable')));
      await tester.pumpAndSettle();
      expect(AiCommentFilterSettings.enabled, isTrue);
    },
  );

  testWidgets('threshold and nested-reply preferences persist independently', (
    tester,
  ) async {
    await showPage(tester);
    await tester.tap(find.byKey(const ValueKey('ai-comment-threshold')));
    await tester.pumpAndSettle();
    tester.widget<Slider>(find.byType(Slider)).onChanged!(0.75);
    await tester.pump();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(AiCommentFilterSettings.threshold, 0.75);
    expect(find.text('0.75'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ai-comment-scan-replies')));
    await tester.pumpAndSettle();
    expect(AiCommentFilterSettings.scanReplies, isFalse);
    expect(AiCommentFilterSettings.enabled, isFalse);
  });

  testWidgets('hidden statistic updates without rebuilding route', (
    tester,
  ) async {
    await showPage(tester);
    expect(find.text('已隐藏 0 条评论'), findsOneWidget);
    count.value = 42;
    await tester.pump();
    expect(find.text('已隐藏 42 条评论'), findsOneWidget);
  });
}
