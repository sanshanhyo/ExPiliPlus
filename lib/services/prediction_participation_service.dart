import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ex_piliplus/models/prediction/prediction_form.dart';
import 'package:ex_piliplus/models/prediction/prediction_snapshot.dart';
import 'package:ex_piliplus/utils/prediction_square.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Uses the controls rendered by the official page, without handling accounts.
class PredictionParticipationService {
  PredictionParticipationService({this.webViewEnvironment});

  @visibleForTesting
  PredictionParticipationService.withPreparedForm({
    required PredictionForm form,
    required Future<Object?> Function(String script) evaluate,
    required Future<Uri?> Function() currentUrl,
    Future<PredictionForm?> Function()? readFreshForm,
  }) : webViewEnvironment = null,
       _form = form,
       _generation = int.parse(form.token),
       _evaluateOverride = evaluate,
       _urlOverride = currentUrl,
       _freshFormOverride = readFreshForm;

  final WebViewEnvironment? webViewEnvironment;
  HeadlessInAppWebView? _webview;
  InAppWebViewController? _controller;
  PredictionForm? _form;
  int _generation = 0;
  bool _submitting = false;
  final Set<String> _attemptedQuestions = {};
  final Set<String> _verifiedQuestions = {};
  final Map<String, String> _restrictedQuestions = {};
  Future<Object?> Function(String script)? _evaluateOverride;
  Future<Uri?> Function()? _urlOverride;
  Future<PredictionForm?> Function()? _freshFormOverride;
  Uri? _source;
  PredictionItem? _item;
  int _loadedCount = 20;

  static const readFormScript = r'''
(() => {
  const visible = el => !!el && el.getClientRects().length > 0;
  const text = el => el?.textContent?.trim() || '';
  const roots = Array.from(document.querySelectorAll('.pdt-card')).filter(visible);
  const titles = Array.from(document.querySelectorAll('.pdt-hero__title')).filter(visible);
  const root = roots.length === 1 ? roots[0] : null;
  const title = titles.length === 1 ? titles[0] : null;
  const notices = Array.from(document.querySelectorAll('[role="alert"], [role="status"], [role="dialog"], [aria-modal="true"]')).filter(visible);
  const restrictionNodes = [...document.querySelectorAll('.pdt-card *'), ...notices];
  const restriction = restrictionNodes.filter(el =>
    visible(el) && text(el).length <= 300 &&
    /(?:(?:仅|只).{0,20}(?:App|APP|app|客户端).{0,20}(?:投注|参与|预测)|请.{0,20}(?:App|APP|app|客户端).{0,20}(?:投注|参与|预测))/.test(text(el)))
    .sort((a, b) => text(a).length - text(b).length)[0];
  const alerts = notices.map(text).filter(value => value && value.length <= 1000);
  if (!visible(root) || !visible(title)) return {
    question: '', options: [], restriction: text(restriction), feedback: alerts
  };
  const amount = root.querySelector('input.pd-stepper__input');
  const submit = root.querySelector('button.pd-submit');
  const metadata = Array.from(document.querySelectorAll('.pdt-meta__item'));
  const status = metadata.find(el => text(el.querySelector('.pdt-meta__label')) === '预测状态');
  const rules = document.querySelector('.pdt-rules__body');
  const mine = Array.from(root.querySelectorAll('.pd-mine')).filter(visible).flatMap(section => {
    const entries = [];
    let option = null;
    for (const row of section.querySelectorAll('.pd-mine__row')) {
      if (!visible(row)) continue;
      const label = text(row.querySelector('.pd-mine__label'));
      const values = Array.from(row.querySelectorAll('.pd-mine__value')).filter(visible);
      if (values.length !== 1) { option = null; continue; }
      if (label === '选项') option = text(values[0]);
      else if (label === '累计投入' && option) {
        entries.push({option, amount: text(values[0])});
        option = null;
      }
    }
    return entries;
  });
  return {
    question: text(title),
    status: text(status?.querySelector('.pdt-meta__value')),
    options: Array.from(root.querySelectorAll('.pd-options > .pd-opt')).filter(visible).map(el => ({
      label: text(el.querySelector('.pd-opt__main')),
      percent: text(el.querySelector('.pd-opt__percent')),
      selected: el.classList.contains('is-active')
    })),
    amount: visible(amount) ? amount.value : null,
    hasAmount: visible(amount),
    hasSubmit: visible(submit),
    submitDisabled: !submit || submit.disabled || submit.classList.contains('is-disabled'),
    balance: text(root.querySelector('.pd-coin__balance')),
    rules: visible(rules) ? rules.innerText.trim() : '',
    myPredictions: mine,
    confirmationVisible: notices.some(el => el.getAttribute('role') === 'dialog' || el.getAttribute('aria-modal') === 'true'),
    restriction: text(restriction),
    feedback: alerts
  };
})()
''';

  static PredictionForm decodeForm({
    required Object? value,
    required String token,
    required String expectedQuestion,
  }) {
    final data = _map(value);
    final question = '${data?['question'] ?? ''}'.trim();
    final options = <PredictionFormOption>[];
    if (data?['options'] case final List values) {
      for (final value in values) {
        if (value is! Map || value['label'] is! String) continue;
        final label = (value['label'] as String).trim();
        if (label.isNotEmpty) {
          final number = double.tryParse(
            '${value['percent'] ?? ''}'.replaceAll('%', '').trim(),
          );
          options.add(
            PredictionFormOption(
              key: label,
              label: label,
              percent:
                  number != null &&
                      number.isFinite &&
                      number >= 0 &&
                      number <= 100
                  ? number
                  : null,
            ),
          );
        }
      }
    }
    final rules = '${data?['rules'] ?? ''}'.trim();
    final minimum = RegExp(r'(?:最低|最少)[^0-9]{0,12}(\d+)').firstMatch(rules);
    final balanceText = '${data?['balance'] ?? ''}'.replaceAll(',', '').trim();
    final balanceMatch = RegExp(
      r'^(?:硬币余额\s*[:：]?\s*)?(\d+(?:\.\d+)?)\s*(?:硬币|枚)?$',
    ).firstMatch(balanceText);
    final balanceNumber = balanceMatch == null
        ? null
        : double.tryParse(balanceMatch.group(1)!);
    final balance =
        balanceNumber != null && balanceNumber.isFinite && balanceNumber >= 0
        ? balanceNumber.floor()
        : null;
    final restriction = '${data?['restriction'] ?? ''}'.trim();
    final records = <PredictionRecord>[];
    if (data?['myPredictions'] case final List values) {
      for (final value in values) {
        if (value is! Map || value['option'] is! String) continue;
        final amount = _coinNumber('${value['amount'] ?? ''}');
        final label = (value['option'] as String).trim();
        if (amount != null && label.isNotEmpty) {
          records.add(
            PredictionRecord(option: label, cumulativeAmount: amount),
          );
        }
      }
    }
    final unique =
        options.map((option) => option.key).toSet().length == options.length;
    String? blocked;
    if (restriction.isNotEmpty) {
      blocked = restriction;
    } else if (question != expectedQuestion.trim()) {
      blocked = '未能核实同一道预测题目，请在官方页面查看或完成登录。';
    } else if (options.isEmpty || !unique) {
      blocked = '官方页面的选项无法唯一核实，请在官方页面操作。';
    } else if (data?['status'] != '进行中') {
      blocked = '官方预测状态：${data?['status'] ?? ''}';
    } else if (data?['hasAmount'] != true || data?['hasSubmit'] != true) {
      blocked = '官方页面当前没有可用的参与表单。';
    }
    return PredictionForm(
      token: token,
      question: question,
      options: options,
      minAmount: minimum == null ? null : int.tryParse(minimum.group(1)!),
      availableCoins: balance,
      availableCoinsText: '${data?['balance'] ?? ''}'.trim(),
      myPredictions: records,
      rules: rules,
      canSubmit: blocked == null,
      blockReason: blocked,
      officialRestriction: restriction.isEmpty ? null : restriction,
    );
  }

  static double? _coinNumber(String value) {
    final match = RegExp(r'^(\d+(?:\.\d+)?)\s*(?:硬币|枚)?$')
        .firstMatch(value.replaceAll(',', '').trim());
    final amount = match == null ? null : double.tryParse(match.group(1)!);
    return amount != null && amount.isFinite && amount >= 0 ? amount : null;
  }

  static Map? _map(Object? value) {
    if (value is String) {
      try {
        value = jsonDecode(value);
      } on FormatException {
        return null;
      }
    }
    return value is Map ? value : null;
  }

  Future<PredictionForm> loadForm(
    Uri source,
    PredictionItem item,
    int loadedCount,
  ) async {
    if (!PredictionSquare.isOfficialUrl(source)) {
      throw const FormatException('Unknown prediction page');
    }
    if (Platform.isLinux) throw UnsupportedError('Headless WebView');
    await dispose();
    if (_verifiedQuestions.remove(item.title)) {
      _attemptedQuestions.remove(item.title);
    }
    _source = source;
    _item = item;
    _loadedCount = loadedCount;
    final generation = _generation;
    final ready = Completer<InAppWebViewController>();
    final webview = HeadlessInAppWebView(
      webViewEnvironment: webViewEnvironment,
      initialUrlRequest: URLRequest(url: WebUri.uri(source)),
      initialSettings: InAppWebViewSettings(javaScriptEnabled: true),
      onWebViewCreated: (controller) {
        if (!ready.isCompleted) ready.complete(controller);
      },
    );
    _webview = webview;
    await webview.run().timeout(const Duration(seconds: 15));
    final controller = await ready.future.timeout(const Duration(seconds: 15));
    if (_generation != generation) {
      throw StateError('Prediction page is closed');
    }
    _controller = controller;
    final scrollLimit = (loadedCount.clamp(20, 2000) / 20).ceil();
    var scrolls = 0;
    int? previousCount;
    var opened = false;
    final deadline = DateTime.now().add(
      Duration(seconds: (15 + scrollLimit * 3).clamp(15, 120)),
    );
    while (DateTime.now().isBefore(deadline)) {
      if (_generation != generation) {
        throw StateError('Prediction page is closed');
      }
      final current = await controller.getUrl().timeout(
        const Duration(seconds: 5),
      );
      if (current != null && !PredictionSquare.isOfficialUrl(current)) {
        break;
      }
      final data = await _evaluate(readFormScript);
      final rendered = _map(data);
      if ('${rendered?['question'] ?? ''}'.isNotEmpty ||
          '${rendered?['restriction'] ?? ''}'.isNotEmpty) {
        return _saveForm(data, item.title, generation);
      }
      if (!opened) {
        final result = await _evaluate(
          PredictionSquare.openQuestionScript(
            item.title,
            loadMore: scrolls < scrollLimit,
            previousScrollCount: previousCount,
          ),
        );
        if (result == 'opened') opened = true;
        if (result == 'ambiguous' || result == 'end') break;
        if (result is String && result.startsWith('scrolled:')) {
          previousCount = int.tryParse(result.substring(9));
          scrolls++;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    return _saveForm(await _evaluate(readFormScript), item.title, generation);
  }

  PredictionForm _saveForm(Object? data, String title, int generation) {
    if (_generation != generation) {
      throw StateError('Prediction page is closed');
    }
    final form = decodeForm(
      value: data,
      token: '$generation',
      expectedQuestion: title,
    );
    final restriction = '${_map(data)?['restriction'] ?? ''}'.trim();
    if (restriction.isNotEmpty) _restrictedQuestions[title] = restriction;
    _form =
        _attemptedQuestions.contains(title) ||
            _restrictedQuestions.containsKey(title)
        ? PredictionForm(
            token: form.token,
            question: form.question,
            options: form.options,
            minAmount: form.minAmount,
            availableCoins: form.availableCoins,
            availableCoinsText: form.availableCoinsText,
            myPredictions: form.myPredictions,
            rules: form.rules,
            canSubmit: false,
            blockReason:
                _restrictedQuestions[title] ??
                '此题已发送过一次提交操作，请先在官方页面核实结果，避免重复投入硬币。',
            officialRestriction:
                _restrictedQuestions[title] ?? form.officialRestriction,
          )
        : form;
    return _form!;
  }

  Future<Object?> _evaluate(String script) {
    if (_evaluateOverride case final evaluate?) return evaluate(script);
    final controller = _controller;
    if (controller == null) throw StateError('Prediction page is closed');
    return controller
        .evaluateJavascript(source: script)
        .timeout(const Duration(seconds: 5));
  }

  Future<Uri?> _currentUrl() async {
    if (_urlOverride case final currentUrl?) return currentUrl();
    return _controller?.getUrl().timeout(const Duration(seconds: 5));
  }

  static String stageScript(String question, String option, int amount) =>
      '''
(() => {
  const live = ${readFormScript.trim()};
  if (live.restriction || live.question !== ${jsonEncode(question)} || live.status !== '进行中') return 'not-ready';
  if (document.querySelector('.pdt-hero__title')?.textContent.trim() !== ${jsonEncode(question)}) return 'question-changed';
  const options = Array.from(document.querySelectorAll('.pdt-card .pd-options > .pd-opt'))
    .filter(el => el.getClientRects().length > 0 && el.querySelector('.pd-opt__main')?.textContent.trim() === ${jsonEncode(option)});
  const input = document.querySelector('.pdt-card input.pd-stepper__input');
  if (options.length !== 1 || !input || !input.getClientRects().length || input.disabled || input.readOnly) return 'unavailable';
  options[0].click();
  const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value')?.set;
  if (!setter) return 'unavailable';
  setter.call(input, ${jsonEncode('$amount')});
  input.dispatchEvent(new Event('input', {bubbles:true}));
  input.dispatchEvent(new Event('change', {bubbles:true}));
  input.blur();
  return 'staged';
})()
''';

  static String clickSubmitScript(String question, String option, int amount) =>
      '''
(() => {
  const live = ${readFormScript.trim()};
  if (live.restriction || live.question !== ${jsonEncode(question)} || live.status !== '进行中') return 'not-ready';
  if (document.querySelector('.pdt-hero__title')?.textContent.trim() !== ${jsonEncode(question)}) return 'question-changed';
  const selected = Array.from(document.querySelectorAll('.pdt-card .pd-opt.is-active'))
    .filter(el => el.getClientRects().length > 0);
  const input = document.querySelector('.pdt-card input.pd-stepper__input');
  const button = document.querySelector('.pdt-card button.pd-submit');
  if (selected.length !== 1 || selected[0].querySelector('.pd-opt__main')?.textContent.trim() !== ${jsonEncode(option)} ||
      !input || input.value.trim() !== ${jsonEncode('$amount')} ||
      !button || !button.getClientRects().length || button.disabled || button.classList.contains('is-disabled')) return 'not-ready';
  button.click();
  return 'clicked';
})()
''';

  /// Uses official records or a new, explicit result message as evidence.
  static PredictionSubmissionResult assessOutcome({
    required PredictionForm before,
    required PredictionForm after,
    required PredictionSubmission request,
    List<String> newFeedback = const [],
    bool confirmationVisible = false,
  }) {
    PredictionSubmissionResult result(
      PredictionSubmissionStatus status,
      String message,
    ) => PredictionSubmissionResult(
      status: status,
      message: message,
      updatedForm: after,
    );
    final messages = newFeedback
        .map((message) => message.trim())
        .where((message) => message.isNotEmpty)
        .toList();
    final sameQuestion =
        before.question.isNotEmpty &&
        after.question == before.question &&
        request.formToken == before.token &&
        request.amount > 0;
    final selected = before.options
        .where((option) => option.key == request.optionKey)
        .toList();
    final successMessage = messages.where(_isSuccessMessage).toList();
    final failureMessage = messages.where(_isFailureMessage).toList();
    var recordChanged = false;
    if (sameQuestion && selected.length == 1) {
      final previous = before.myPredictions
          .where((record) => record.option == selected.single.label)
          .toList();
      final current = after.myPredictions
          .where((record) => record.option == selected.single.label)
          .toList();
      if (previous.length == 1 && current.length == 1) {
        recordChanged =
            ((current.single.cumulativeAmount -
                        previous.single.cumulativeAmount) -
                    request.amount)
                .abs() <
            0.000001;
      }
    }
    if (sameQuestion &&
        !confirmationVisible &&
        failureMessage.isEmpty &&
        (recordChanged || successMessage.isNotEmpty)) {
      return result(
        PredictionSubmissionStatus.success,
        successMessage.isNotEmpty
            ? successMessage.join('\n')
            : '已核实官方“我的预测”中，同一题目和选项的累计投入增加了 ${request.amount} 枚硬币。',
      );
    }
    if (sameQuestion &&
        !confirmationVisible &&
        !recordChanged &&
        successMessage.isEmpty &&
        failureMessage.isNotEmpty) {
      return result(
        PredictionSubmissionStatus.error,
        failureMessage.join('\n'),
      );
    }
    return result(
      PredictionSubmissionStatus.unknown,
      messages.isNotEmpty
          ? messages.join('\n')
          : '暂未核实官方参与记录的变化，请核对同一官方表单，避免重复提交。',
    );
  }

  static bool _isSuccessMessage(String message) => RegExp(
    r'^(?:预测成功|参与成功|参与预测成功|投注成功|提交预测成功|提交成功)[！!。\s]*$',
  ).hasMatch(message);

  static bool _isFailureMessage(String message) => RegExp(
    r'^(?:预测失败|参与失败|投注失败|提交失败|提交预测失败|操作失败|请求失败|余额不足|硬币不足|投入失败)(?:[！!。:：,，].*)?$',
  ).hasMatch(message);

  Future<PredictionForm?> _readFreshForm() async {
    if (_freshFormOverride case final readFresh?) return readFresh();
    final source = _source;
    final item = _item;
    if (source == null || item == null || _evaluateOverride != null) {
      return null;
    }
    final verifier = PredictionParticipationService(
      webViewEnvironment: webViewEnvironment,
    );
    try {
      return await verifier
          .loadForm(source, item, _loadedCount)
          .timeout(const Duration(seconds: 12));
    } catch (_) {
      return null;
    } finally {
      await verifier.dispose();
    }
  }

  Future<PredictionSubmissionResult> _verifyAfterSubmission({
    required PredictionForm before,
    required PredictionSubmission request,
    required Set<String> baselineFeedback,
  }) async {
    PredictionSubmissionResult recordResult(PredictionSubmissionResult result) {
      if (result.status == PredictionSubmissionStatus.success) {
        _verifiedQuestions.add(before.question);
      }
      return result;
    }

    PredictionForm? latest;
    var messages = <String>[];
    final observedFeedback = <String>{};
    var confirmation = false;
    for (var attempt = 0; attempt < 4; attempt++) {
      if (_generation.toString() != request.formToken) {
        return PredictionSubmissionResult(
          status: PredictionSubmissionStatus.unknown,
          message: '官方结果核验中断，请核对参与记录，避免重复提交。',
          updatedForm: latest,
        );
      }
      await Future<void>.delayed(
        Duration(milliseconds: attempt == 0 ? 700 : 500),
      );
      Map? afterData;
      try {
        afterData = _map(await _evaluate(readFormScript));
      } catch (_) {
        continue;
      }
      if (afterData == null) continue;
      latest = decodeForm(
        value: afterData,
        token: before.token,
        expectedQuestion: before.question,
      );
      final blocked = '${afterData['restriction'] ?? ''}'.trim();
      if (blocked.isNotEmpty) {
        _restrictedQuestions[before.question] = blocked;
        return PredictionSubmissionResult(
          status: PredictionSubmissionStatus.error,
          message: blocked,
          updatedForm: latest,
        );
      }
      observedFeedback.addAll(
        (afterData['feedback'] as List?)?.whereType<String>().where(
              (text) =>
                  text.trim().isNotEmpty && !baselineFeedback.contains(text),
            ) ??
            [],
      );
      messages = observedFeedback.toList();
      confirmation = afterData['confirmationVisible'] == true;
      final assessed = assessOutcome(
        before: before,
        after: latest,
        request: request,
        newFeedback: messages,
        confirmationVisible: confirmation,
      );
      if (confirmation || assessed.status == PredictionSubmissionStatus.error) {
        return assessed;
      }
      if (assessed.status == PredictionSubmissionStatus.success &&
          messages.any(_isSuccessMessage)) {
        // The success toast can appear before the displayed balance updates.
        PredictionForm? refreshed;
        for (var balanceRead = 0; balanceRead < 2; balanceRead++) {
          await Future<void>.delayed(
            Duration(milliseconds: balanceRead == 0 ? 700 : 1000),
          );
          final candidate = await _readFreshForm();
          if (candidate?.question == before.question) refreshed = candidate;
          final blocked = candidate?.officialRestriction;
          if (blocked != null && blocked.isNotEmpty) {
            _restrictedQuestions[before.question] = blocked;
            return PredictionSubmissionResult(
              status: PredictionSubmissionStatus.error,
              message: blocked,
              updatedForm: candidate,
            );
          }
          if (refreshed != null &&
              refreshed.availableCoinsText.isNotEmpty &&
              refreshed.availableCoinsText != before.availableCoinsText) {
            break;
          }
          if (_source == null && _freshFormOverride == null) break;
        }
        return recordResult(
          PredictionSubmissionResult(
            status: assessed.status,
            message: assessed.message,
            updatedForm: refreshed?.question == before.question
                ? refreshed
                : latest,
          ),
        );
      }
    }
    if (!confirmation) {
      final fresh = await _readFreshForm();
      if (fresh != null) {
        latest = fresh;
        final blocked = fresh.officialRestriction;
        if (blocked != null && blocked.isNotEmpty) {
          _restrictedQuestions[before.question] = blocked;
          return PredictionSubmissionResult(
            status: PredictionSubmissionStatus.error,
            message: blocked,
            updatedForm: fresh,
          );
        }
        return recordResult(
          assessOutcome(
            before: before,
            after: fresh,
            request: request,
            newFeedback: messages,
            confirmationVisible: false,
          ),
        );
      }
    }
    if (latest != null) {
      final assessed = assessOutcome(
        before: before,
        after: latest,
        request: request,
        newFeedback: messages,
        confirmationVisible: confirmation,
      );
      // A changed record without an independent reread can be optimistic UI.
      return assessed.status == PredictionSubmissionStatus.success &&
              !messages.any(_isSuccessMessage) &&
              _source != null
          ? PredictionSubmissionResult(
              status: PredictionSubmissionStatus.unknown,
              message: '官方页面已显示参与记录变化，但独立复核未完成，请核对记录，避免重复提交。',
              updatedForm: latest,
            )
          : recordResult(assessed);
    }
    return const PredictionSubmissionResult(
      status: PredictionSubmissionStatus.unknown,
      message: '官方提交结果尚未核实，请查看同一官方表单，避免重复提交。',
    );
  }

  Future<PredictionSubmissionResult> submit(
    PredictionSubmission request,
  ) async {
    PredictionForm? newest = _form;
    PredictionSubmissionResult error(String text) => PredictionSubmissionResult(
      status: PredictionSubmissionStatus.error,
      message: text,
      updatedForm: newest,
    );
    final form = _form;
    if (_submitting ||
        form == null ||
        (_controller == null && _evaluateOverride == null) ||
        request.formToken != form.token ||
        !form.canSubmit ||
        _attemptedQuestions.contains(form.question) ||
        _restrictedQuestions.containsKey(form.question)) {
      return error(
        _restrictedQuestions[form?.question] ??
            form?.blockReason ??
            '确认已过期或提交正在处理中，请先核实官方页面。',
      );
    }
    final option = form.options
        .where((option) => option.key == request.optionKey)
        .toList();
    if (option.length != 1 ||
        request.amount < 1 ||
        (form.minAmount != null && request.amount < form.minAmount!) ||
        (form.availableCoins != null &&
            request.amount > form.availableCoins!)) {
      return error('选项或硬币数量无法核实。');
    }
    _submitting = true;
    var attempted = false;
    try {
      final current = await _currentUrl();
      if (current == null || !PredictionSquare.isOfficialUrl(current)) {
        return error('官方页面已跳转，请重新核实题目和登录状态。');
      }
      final freshData = await _evaluate(readFormScript);
      final baselineFeedback =
          (_map(freshData)?['feedback'] as List?)
              ?.whereType<String>()
              .toSet() ??
          <String>{};
      final freshRestriction = '${_map(freshData)?['restriction'] ?? ''}'
          .trim();
      if (freshRestriction.isNotEmpty) {
        _restrictedQuestions[form.question] = freshRestriction;
        return error(freshRestriction);
      }
      final fresh = decodeForm(
        value: freshData,
        token: form.token,
        expectedQuestion: form.question,
      );
      newest = fresh;
      if (!fresh.canSubmit ||
          !listEquals(
            fresh.options.map((option) => option.label).toList(),
            form.options.map((option) => option.label).toList(),
          )) {
        return error(fresh.blockReason ?? '官方题目或选项已变化，请重新核实。');
      }
      if (fresh.rules != form.rules ||
          (fresh.availableCoins != null &&
              request.amount > fresh.availableCoins!)) {
        return error('官方规则或可用硬币已变化，请重新核实。');
      }
      if (_generation.toString() != request.formToken) return error('确认已过期。');
      if (await _evaluate(
            stageScript(form.question, option.single.label, request.amount),
          ) !=
          'staged') {
        return error('官方表单当前无法接受所选选项和硬币数量。');
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final staged = _map(await _evaluate(readFormScript));
      if (staged != null) {
        newest = decodeForm(
          value: staged,
          token: form.token,
          expectedQuestion: form.question,
        );
      }
      final restriction = '${staged?['restriction'] ?? ''}'.trim();
      if (restriction.isNotEmpty) {
        _restrictedQuestions[form.question] = restriction;
        return error(restriction);
      }
      final selected =
          (staged?['options'] as List?)
              ?.where((value) => value is Map && value['selected'] == true)
              .toList() ??
          [];
      if (_generation.toString() != request.formToken ||
          staged?['question'] != form.question ||
          staged?['status'] != '进行中' ||
          selected.length != 1 ||
          (selected.single as Map)['label'] != option.single.label ||
          '${staged?['amount']}'.trim() != '${request.amount}' ||
          staged?['submitDisabled'] != false) {
        return error('官方表单未确认相同的题目、选项和硬币数量，已停止提交。');
      }
      _attemptedQuestions.add(form.question);
      attempted = true;
      final clicked = await _evaluate(
        clickSubmitScript(form.question, option.single.label, request.amount),
      );
      if (clicked != 'clicked') {
        _attemptedQuestions.remove(form.question);
        attempted = false;
        return error('官方提交按钮状态已变化，已停止操作。');
      }
      return await _verifyAfterSubmission(
        before: fresh,
        request: request,
        baselineFeedback: baselineFeedback,
      );
    } catch (_) {
      return PredictionSubmissionResult(
        status: attempted
            ? PredictionSubmissionStatus.unknown
            : PredictionSubmissionStatus.error,
        message: attempted
            ? '官方提交结果尚未核实，请查看同一官方表单，避免重复提交。'
            : '官方表单暂时不可用，本次未操作提交按钮。',
        updatedForm: newest,
      );
    } finally {
      _submitting = false;
    }
  }

  HeadlessInAppWebView? takeWebview() {
    final view = _webview;
    _webview = null;
    _controller = null;
    _form = null;
    _generation++;
    return view;
  }

  Future<void> dispose() async {
    _generation++;
    final view = _webview;
    _webview = null;
    _controller = null;
    _form = null;
    if (view != null) {
      try {
        await view.dispose().timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
  }
}
