import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'dart:async';

import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/models/prediction/prediction_snapshot.dart';
import 'package:ex_piliplus/pages/prediction/view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final source = Uri.parse(
    'https://www.bilibili.com/blackboard/era/FrfMUTqjlci54bkq.html',
  );
  const snapshot = PredictionSnapshot(
    title: '预测广场',
    items: [
      PredictionItem(
        title: '测试公开题目',
        status: '进行中',
        metadata: '硬币奖池：100',
        hasMoreOptions: true,
        options: [PredictionOption(label: '会', percent: 42)],
      ),
    ],
  );

  Widget app(
    Future<PredictionSnapshot> Function(Uri) load, {
    void Function(Uri)? open,
    void Function(Uri, String, int)? openQuestion,
    Future<PredictionSnapshot> Function()? loadMore,
    VoidCallback? disposeLoader,
  }) => MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: PredictionPage(
      source: source,
      load: load,
      openOfficial: open ?? (_) {},
      openQuestion: openQuestion ?? (_, _, _) {},
      loadMore: loadMore,
      disposeLoader: disposeLoader,
    ),
  );

  testWidgets('renders native percentages and marks incomplete options', (
    tester,
  ) async {
    final pending = Completer<PredictionSnapshot>();
    await tester.pumpWidget(app((_) => pending.future));
    expect(find.byType(GlassMotion), findsOneWidget);
    pending.complete(snapshot);
    await tester.pumpAndSettle();
    expect(find.text('测试公开题目'), findsOneWidget);
    expect(find.text('42%'), findsOneWidget);
    expect(find.text('预测广场'), findsOneWidget);
    expect(find.text('查看详情与参与'), findsNothing);
    expect(find.byTooltip('查看详情与参与'), findsOneWidget);
    expect(find.text('点击题目查看详情，参与条件以官方页面实际状态为准。部分选项可能折叠。'), findsNothing);
    expect(find.text('还有其他选项，可在官方网页查看'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      .42,
    );
  });

  testWidgets('offers retry and official page after a load error', (
    tester,
  ) async {
    var attempts = 0;
    Uri? opened;
    await tester.pumpWidget(
      app((_) async {
        if (attempts++ == 0) throw StateError('Unavailable');
        return snapshot;
      }, open: (uri) => opened = uri),
    );
    await tester.pumpAndSettle();
    expect(find.text('暂时无法读取预测内容，请刷新或打开官方网页。'), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    expect(opened, source);
    await tester.tap(find.text('刷新'));
    await tester.pumpAndSettle();
    expect(find.text('测试公开题目'), findsOneWidget);
    expect(attempts, 2);
  });

  testWidgets('opens the selected question through its official source page', (
    tester,
  ) async {
    Uri? openedSource;
    String? openedQuestion;
    await tester.pumpWidget(
      app(
        (_) async => snapshot,
        openQuestion: (uri, question, loadedCount) {
          openedSource = uri;
          openedQuestion = question;
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('查看详情与参与'));
    await tester.pumpAndSettle();
    expect(openedSource, isNull);
    await tester.tap(find.byTooltip('打开哔哩哔哩官方预测网页'));
    expect(openedSource, source);
    expect(openedQuestion, '测试公开题目');
  });

  testWidgets('loads additional questions without duplicating earlier cards', (
    tester,
  ) async {
    var moreCalls = 0;
    int? openedCount;
    await tester.pumpWidget(
      app(
        (_) async => snapshot,
        loadMore: () async {
          moreCalls++;
          return PredictionSnapshot(
            title: snapshot.title,
            hasMore: false,
            items: [
              ...snapshot.items,
              const PredictionItem(
                title: '后续题目',
                status: '已开奖',
                metadata: '已结束',
                options: [PredictionOption(label: '是', percent: 100)],
              ),
            ],
          );
        },
        openQuestion: (_, _, count) => openedCount = count,
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('加载更多题目'));
    await tester.tap(find.text('加载更多题目'));
    await tester.pumpAndSettle();
    expect(moreCalls, 1);
    expect(find.text('测试公开题目'), findsOneWidget);
    await tester.ensureVisible(find.text('没有更多题目了'));
    expect(find.text('后续题目'), findsOneWidget);
    expect(find.text('没有更多题目了'), findsOneWidget);
    expect(find.text('加载更多题目'), findsNothing);
    await tester.tap(find.byTooltip('查看详情与参与').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('打开哔哩哔哩官方预测网页'));
    expect(openedCount, 2);
  });

  testWidgets('keeps loaded cards when loading more fails and permits retry', (
    tester,
  ) async {
    var moreCalls = 0;
    await tester.pumpWidget(
      app(
        (_) async => snapshot,
        loadMore: () async {
          if (moreCalls++ == 0) throw StateError('Unavailable');
          return PredictionSnapshot(
            title: snapshot.title,
            items: snapshot.items,
            hasMore: false,
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('加载更多题目'));
    await tester.tap(find.text('加载更多题目'));
    await tester.pumpAndSettle();
    expect(find.text('测试公开题目'), findsOneWidget);
    expect(find.text('加载更多失败，已加载的题目仍可查看，请重试。'), findsOneWidget);
    await tester.ensureVisible(find.text('加载更多题目'));
    await tester.tap(find.text('加载更多题目'));
    await tester.pumpAndSettle();
    expect(moreCalls, 2);
    expect(find.text('没有更多题目了'), findsOneWidget);
  });

  testWidgets('releases the page loader when leaving the native page', (
    tester,
  ) async {
    var disposed = false;
    await tester.pumpWidget(
      app((_) async => snapshot, disposeLoader: () => disposed = true),
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    expect(disposed, isTrue);
  });
}
