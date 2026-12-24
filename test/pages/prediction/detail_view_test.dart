import 'dart:async';

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/prediction/prediction_form.dart';
import 'package:ex_piliplus/models/prediction/prediction_snapshot.dart';
import 'package:ex_piliplus/pages/prediction/detail_view.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const item = PredictionItem(
    title: '测试题目',
    status: '进行中',
    metadata: '公开奖池',
    options: [PredictionOption(label: '会', percent: 30)],
  );
  const form = PredictionForm(
    token: 'form',
    question: '测试题目',
    options: [PredictionFormOption(key: 'yes', label: '会')],
    canSubmit: true,
    minAmount: 1,
    availableCoins: 20,
    availableCoinsText: '硬币余额：20.7',
  );
  const button = ValueKey('predictionSubmitButton');
  Widget app({
    PredictionForm supplied = form,
    Future<PredictionSubmissionResult> Function(PredictionSubmission)? submit,
    Future<void> Function()? refresh,
  }) => MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: PredictionDetailPage(
      item: item,
      loadForm: () async => supplied,
      submit: submit,
      openOfficial: () {},
      refreshAccountBalance: refresh,
    ),
  );
  Future<void> expectResultNotice(WidgetTester tester, String message) async {
    // Let the submission resolve and paint without settling the countdown.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final notice = find.byKey(const ValueKey('predictionResultNotice'));
    expect(notice, findsOneWidget);
    expect(
      find.descendant(of: notice, matching: find.text(message)),
      findsOneWidget,
    );
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final rect = tester.getRect(notice);
    if (PlatformUtils.isDesktop) {
      expect(rect.right, closeTo(screen.width - 16, 1));
      expect(rect.bottom, closeTo(screen.height - 16, 1));
    } else {
      expect(rect.center.dx, closeTo(screen.width / 2, 1));
      expect(rect.top, closeTo(16, 1));
    }
    await tester.pump(const Duration(seconds: 4));
    expect(notice, findsOneWidget);
  }

  Future<void> prepare(WidgetTester tester) async {
    await tester.tap(find.text('会'));
    await tester.enterText(find.byType(TextField), '10');
    await tester.scrollUntilVisible(
      find.byKey(button),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'explicit submission needs one tap and result notice expires without blocking',
    (tester) async {
      final requests = <PredictionSubmission>[];
      final pending = Completer<PredictionSubmissionResult>();
      var refreshes = 0;
      await tester.pumpWidget(
        app(
          submit: (request) {
            requests.add(request);
            return pending.future;
          },
          refresh: () async {
            refreshes++;
          },
        ),
      );
      await tester.pumpAndSettle();
      await prepare(tester);
      expect(find.text('提交预测 10 硬币'), findsOneWidget);
      await tester.tap(find.byKey(button));
      await tester.tap(find.byKey(button));
      await tester.pump();
      expect(find.byType(AlertDialog), findsNothing);
      expect(requests.length, 1);
      expect(requests.single.formToken, form.token);
      expect(requests.single.optionKey, 'yes');
      expect(requests.single.amount, 10);
      pending.complete(
        PredictionSubmissionResult(
          status: PredictionSubmissionStatus.success,
          message: '官方已确认参与',
          updatedForm: PredictionForm(
            token: 'updated-form',
            question: '测试题目',
            options: form.options,
            canSubmit: true,
            availableCoins: 10,
            availableCoinsText: '硬币余额：10.7',
          ),
        ),
      );
      await expectResultNotice(tester, '官方已确认参与');
      final notice = find.byKey(const ValueKey('predictionResultNotice'));
      expect(refreshes, 1);
      await tester.scrollUntilVisible(
        find.text('硬币余额：10.7'),
        -100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('硬币余额：10.7'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(button),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.widget<FilledButton>(find.byKey(button)).onPressed, isNull);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(notice, findsNothing);
    },
  );

  testWidgets('official App restriction disables all participation controls', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        supplied: PredictionForm(
          token: 'restricted',
          question: item.title,
          options: form.options,
          canSubmit: false,
          blockReason: '请在哔哩哔哩App内参与预测',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('请在哔哩哔哩App内参与预测'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    await tester.scrollUntilVisible(
      find.byKey(button),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.widget<FilledButton>(find.byKey(button)).onPressed, isNull);
  });

  testWidgets(
    'unknown outcome keeps duplicate protection after notice disappears',
    (tester) async {
      var count = 0;
      await tester.pumpWidget(
        app(
          submit: (_) async {
            count++;
            return const PredictionSubmissionResult(
              status: PredictionSubmissionStatus.unknown,
              message: '官方结果未确认',
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('会'));
      await tester.enterText(find.byType(TextField), '21');
      await tester.pumpAndSettle();
      expect(find.text('请输入符合官方规则的硬币数量'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '10');
      await tester.scrollUntilVisible(
        find.byKey(button),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(button));
      await expectResultNotice(tester, '官方结果未确认');
      expect(count, 1);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text('官方结果未确认'), findsNothing);
      expect(
        tester
            .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.refresh))
            .onPressed,
        isNull,
      );
      expect(tester.widget<FilledButton>(find.byKey(button)).onPressed, isNull);
    },
  );

  testWidgets('percentages align right and use the ten point color threshold', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        supplied: const PredictionForm(
          token: 'percent',
          question: '测试题目',
          canSubmit: true,
          options: [
            PredictionFormOption(key: 'a', label: '选项 A', percent: 45),
            PredictionFormOption(key: 'b', label: '选项 B', percent: 35),
            PredictionFormOption(key: 'c', label: '选项 C', percent: 20),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final entry in {
      'a': Colors.blue.shade700,
      'b': Colors.blue.shade700,
      'c': Colors.green.shade700,
    }.entries) {
      expect(
        tester
            .widget<Text>(
              find.byKey(ValueKey('predictionPercent-${entry.key}')),
            )
            .style!
            .color,
        entry.value,
      );
    }
    expect(
      tester.getTopLeft(find.text('45%')).dx,
      greaterThan(tester.getTopRight(find.text('选项 A')).dx),
    );
  });

  testWidgets('rule headings, numbered rules and decimal notes are separate', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        supplied: PredictionForm(
          token: 'rules',
          question: item.title,
          options: form.options,
          canSubmit: true,
          rules: '结算规则1. 预测正确时按规则结算2. 预测错误时无法获得奖励注：不足0.1硬币按0处理',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('结算规则'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('结算规则'), findsOneWidget);
    expect(find.text('1. 预测正确时按规则结算'), findsOneWidget);
    expect(find.text('2. 预测错误时无法获得奖励'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('注：不足0.1硬币按0处理'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('注：不足0.1硬币按0处理'), findsOneWidget);
  });
}
