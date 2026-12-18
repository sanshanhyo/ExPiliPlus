import 'package:ex_piliplus/models/prediction/prediction_form.dart';
import 'package:ex_piliplus/services/prediction_participation_service.dart';
import 'package:ex_piliplus/utils/prediction_square.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, Object?> page({
    String question = 'Fixture question',
    String restriction = '',
    bool selected = false,
    bool disabled = false,
  }) => {
    'question': question,
    'status': '进行中',
    'options': [
      {'label': 'Option A', 'selected': selected},
      {'label': 'Option B', 'selected': false},
    ],
    'amount': '1',
    'hasAmount': true,
    'hasSubmit': true,
    'submitDisabled': disabled,
    'balance': '100',
    'rules': '每次最低投入1枚硬币。',
    'restriction': restriction,
    'feedback': <String>[],
  };

  PredictionForm form(Map<String, Object?> data) =>
      PredictionParticipationService.decodeForm(
        value: data,
        token: '1',
        expectedQuestion: 'Fixture question',
      );

  const request = PredictionSubmission(
    formToken: '1',
    optionKey: 'Option A',
    amount: 1,
  );

  test('reads the full visible form without inventing amount limits', () {
    final parsed = form(page());
    expect(parsed.canSubmit, isTrue);
    expect(parsed.options.map((option) => option.label), [
      'Option A',
      'Option B',
    ]);
    expect(parsed.minAmount, 1);
    expect(parsed.maxAmount, isNull);
    expect(parsed.stepAmount, isNull);
    expect(parsed.availableCoins, 100);
  });

  test(
    'preserves percentages, rule line breaks and the exact visible balance',
    () {
      final data = page()
        ..['balance'] = '硬币余额：12.7'
        ..['rules'] = '第一条\n第二条\n第三条'
        ..['options'] = [
          {'label': 'Option A', 'percent': '42.5%'},
          {'label': 'Option B', 'percent': '57.5%'},
        ];
      final parsed = form(data);
      expect(parsed.options.map((option) => option.percent), [42.5, 57.5]);
      expect(parsed.availableCoinsText, '硬币余额：12.7');
      expect(parsed.rules, '第一条\n第二条\n第三条');
    },
  );

  PredictionForm recordForm(
    double amount, {
    String option = 'Option A',
    String question = 'Fixture question',
  }) => form(
    page(question: question)
      ..['myPredictions'] = [
        {'option': option, 'amount': '$amount'},
      ],
  );

  test('verifies the exact increase on the same question and option', () {
    final after = recordForm(1001);
    final result = PredictionParticipationService.assessOutcome(
      before: recordForm(1000),
      after: after,
      request: request,
    );
    expect(result.status, PredictionSubmissionStatus.success);
    expect(result.updatedForm, same(after));
  });

  test('never infers success from balance changes or unrelated records', () {
    for (final after in [
      form(page()..['balance'] = '99'),
      recordForm(1001, option: 'Option B'),
      recordForm(1002),
      recordForm(1001, question: 'Other'),
    ]) {
      expect(
        PredictionParticipationService.assessOutcome(
          before: recordForm(1000),
          after: after,
          request: request,
        ).status,
        PredictionSubmissionStatus.unknown,
      );
    }
  });

  test('missing or duplicated previous records cannot prove an increase', () {
    final duplicate = form(
      page()
        ..['myPredictions'] = [
          {'option': 'Option A', 'amount': '1000'},
          {'option': 'Option A', 'amount': '1000'},
        ],
    );
    for (final before in [form(page()), duplicate]) {
      expect(
        PredictionParticipationService.assessOutcome(
          before: before,
          after: recordForm(1001),
          request: request,
        ).status,
        PredictionSubmissionStatus.unknown,
      );
    }
  });

  test('accepts a new explicit result but leaves confirmation and conflicts unknown', () {
    expect(
      PredictionParticipationService.assessOutcome(
        before: form(page()),
        after: form(page()),
        request: request,
        newFeedback: ['预测成功！'],
      ).status,
      PredictionSubmissionStatus.success,
    );
    expect(
      PredictionParticipationService.assessOutcome(
        before: form(page()),
        after: form(page()),
        request: request,
        newFeedback: ['提交失败，请稍后再试'],
      ).status,
      PredictionSubmissionStatus.error,
    );
    expect(
      PredictionParticipationService.assessOutcome(
        before: recordForm(1000),
        after: recordForm(1001),
        request: request,
        confirmationVisible: true,
      ).status,
      PredictionSubmissionStatus.unknown,
    );
    expect(
      PredictionParticipationService.assessOutcome(
        before: recordForm(1000),
        after: recordForm(1001),
        request: request,
        newFeedback: ['提交失败，请稍后再试'],
      ).status,
      PredictionSubmissionStatus.unknown,
    );
  });

  test(
    'preserves an official App-only restriction and disables submission',
    () {
      const message = '当前仅允许在App内投注';
      final parsed = form(page(restriction: message));
      expect(parsed.canSubmit, isFalse);
      expect(parsed.blockReason, message);
    },
  );

  test(
    'reads the integer amount available from a labelled decimal balance',
    () {
      final parsed = form(page()..['balance'] = '硬币余额：12.7');
      expect(parsed.availableCoins, 12);
      expect(form(page()..['balance'] = '硬币余额：0.9').availableCoins, 0);
    },
  );

  test('rejects a different question, repeated options and a closed form', () {
    expect(form(page(question: 'Other')).canSubmit, isFalse);
    final duplicate = page()
      ..['options'] = [
        {'label': 'same'},
        {'label': 'same'},
      ];
    expect(form(duplicate).canSubmit, isFalse);
    final closed = page()..['status'] = '已封盘';
    expect(form(closed).canSubmit, isFalse);
  });

  test('an expired confirmation never touches the official controls', () async {
    var calls = 0;
    final service = PredictionParticipationService.withPreparedForm(
      form: form(page()),
      currentUrl: () async => Uri.parse(PredictionSquare.url),
      evaluate: (_) async {
        calls++;
        return null;
      },
    );
    final result = await service.submit(
      const PredictionSubmission(
        formToken: 'old',
        optionKey: 'Option A',
        amount: 1,
      ),
    );
    expect(result.status, PredictionSubmissionStatus.error);
    expect(calls, 0);
  });

  test(
    'a changed official question stops before selection or submission',
    () async {
      var calls = 0;
      final service = PredictionParticipationService.withPreparedForm(
        form: form(page()),
        currentUrl: () async => Uri.parse(PredictionSquare.url),
        evaluate: (_) async {
          calls++;
          return page(question: 'Changed');
        },
      );
      expect(
        (await service.submit(request)).status,
        PredictionSubmissionStatus.error,
      );
      expect(calls, 1);
    },
  );

  test('an official restriction after staging stops before submit', () async {
    var reads = 0;
    var clicks = 0;
    final service = PredictionParticipationService.withPreparedForm(
      form: form(page()),
      currentUrl: () async => Uri.parse(PredictionSquare.url),
      evaluate: (script) async {
        if (script == PredictionParticipationService.readFormScript) {
          return reads++ == 0
              ? page()
              : page(selected: true, restriction: '仅允许在App内投注');
        }
        if (script ==
            PredictionParticipationService.stageScript(
              'Fixture question',
              'Option A',
              1,
            )) {
          return 'staged';
        }
        clicks++;
        return 'clicked';
      },
    );
    final result = await service.submit(request);
    expect(result.status, PredictionSubmissionStatus.error);
    expect(result.message, '仅允许在App内投注');
    expect(clicks, 0);
  });

  test('a disabled official submit control prevents submission', () async {
    var reads = 0;
    var clicks = 0;
    final service = PredictionParticipationService.withPreparedForm(
      form: form(page()),
      currentUrl: () async => Uri.parse(PredictionSquare.url),
      evaluate: (script) async {
        if (script == PredictionParticipationService.readFormScript) {
          return reads++ == 0 ? page() : page(selected: true, disabled: true);
        }
        if (script ==
            PredictionParticipationService.stageScript(
              'Fixture question',
              'Option A',
              1,
            )) {
          return 'staged';
        }
        clicks++;
        return 'clicked';
      },
    );
    expect(
      (await service.submit(request)).status,
      PredictionSubmissionStatus.error,
    );
    expect(clicks, 0);
  });

  test(
    'concurrent and repeated submissions activate the first control once',
    () async {
      var reads = 0;
      var clicks = 0;
      final service = PredictionParticipationService.withPreparedForm(
        form: form(page()),
        currentUrl: () async => Uri.parse(PredictionSquare.url),
        evaluate: (script) async {
          if (script == PredictionParticipationService.readFormScript) {
            return page(selected: reads++ > 0);
          }
          if (script ==
              PredictionParticipationService.stageScript(
                'Fixture question',
                'Option A',
                1,
              )) {
            return 'staged';
          }
          if (script ==
              PredictionParticipationService.clickSubmitScript(
                'Fixture question',
                'Option A',
                1,
              )) {
            clicks++;
            return 'clicked';
          }
          fail('Unexpected script');
        },
      );
      final results = await Future.wait([
        service.submit(request),
        service.submit(request),
      ]);
      expect(
        results.map((result) => result.status),
        containsAll([
          PredictionSubmissionStatus.unknown,
          PredictionSubmissionStatus.error,
        ]),
      );
      expect(
        (await service.submit(request)).status,
        PredictionSubmissionStatus.error,
      );
      expect(clicks, 1);
    },
  );

  test(
    'a lost submit response stays uncertain and cannot be retried',
    () async {
      var reads = 0;
      var clicks = 0;
      final service = PredictionParticipationService.withPreparedForm(
        form: form(page()),
        currentUrl: () async => Uri.parse(PredictionSquare.url),
        evaluate: (script) async {
          if (script == PredictionParticipationService.readFormScript) {
            return page(selected: reads++ > 0);
          }
          if (script ==
              PredictionParticipationService.stageScript(
                'Fixture question',
                'Option A',
                1,
              )) {
            return 'staged';
          }
          clicks++;
          throw StateError('fixture lost response');
        },
      );
      expect(
        (await service.submit(request)).status,
        PredictionSubmissionStatus.unknown,
      );
      expect(
        (await service.submit(request)).status,
        PredictionSubmissionStatus.error,
      );
      expect(clicks, 1);
    },
  );

  test('old success messages do not confirm a new submission', () async {
    var reads = 0;
    final service = PredictionParticipationService.withPreparedForm(
      form: form(page()),
      currentUrl: () async => Uri.parse(PredictionSquare.url),
      evaluate: (script) async {
        if (script == PredictionParticipationService.readFormScript) {
          return page(selected: reads++ > 0)..['feedback'] = ['预测成功！'];
        }
        if (script ==
            PredictionParticipationService.stageScript(
              'Fixture question',
              'Option A',
              1,
            )) {
          return 'staged';
        }
        return 'clicked';
      },
    );
    final result = await service.submit(request);
    expect(result.status, PredictionSubmissionStatus.unknown);
    expect(result.updatedForm, isNotNull);
  });

  test(
    'rereads balance after an early success message without resubmitting',
    () async {
      var reads = 0;
      var freshReads = 0;
      var submits = 0;
      final service = PredictionParticipationService.withPreparedForm(
        form: form(page()),
        currentUrl: () async => Uri.parse(PredictionSquare.url),
        readFreshForm: () async {
          freshReads++;
          return form(page()..['balance'] = '硬币余额：99.0');
        },
        evaluate: (script) async {
          if (script == PredictionParticipationService.readFormScript) {
            final current = page(selected: reads > 0);
            if (reads++ >= 2) current['feedback'] = ['预测成功！'];
            return current;
          }
          if (script ==
              PredictionParticipationService.stageScript(
                'Fixture question',
                'Option A',
                1,
              )) {
            return 'staged';
          }
          submits++;
          return 'clicked';
        },
      );
      final result = await service.submit(request);
      expect(result.status, PredictionSubmissionStatus.success);
      expect(result.updatedForm?.availableCoinsText, '硬币余额：99.0');
      expect(freshReads, 1);
      expect(submits, 1);
      expect(
        (await service.submit(request)).status,
        PredictionSubmissionStatus.error,
      );
    },
  );
}
