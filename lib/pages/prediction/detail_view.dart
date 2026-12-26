import 'dart:async';

import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/pages/prediction/mobile_prediction.dart';

import 'package:ex_piliplus/common/widgets/floating_notice.dart';
import 'package:ex_piliplus/models/prediction/prediction_form.dart';
import 'package:ex_piliplus/models/prediction/prediction_snapshot.dart';
import 'package:ex_piliplus/pages/main/widgets/desktop_shortcut_help.dart';
import 'package:ex_piliplus/pages/prediction/option_style.dart';
import 'package:ex_piliplus/pages/prediction/rule_text.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/scroll_controller_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class PredictionDetailPage extends StatefulWidget {
  const PredictionDetailPage({
    super.key,
    required this.item,
    required this.openOfficial,
    this.loadForm,
    this.submit,
    this.disposeParticipation,
    this.continueOfficial,
    this.refreshAccountBalance,
  });

  final PredictionItem item;
  final FutureOr<void> Function() openOfficial;
  final Future<PredictionForm> Function()? loadForm;
  final Future<PredictionSubmissionResult> Function(PredictionSubmission)?
  submit;
  final VoidCallback? disposeParticipation;
  final Future<void> Function()? continueOfficial;
  final Future<void> Function()? refreshAccountBalance;

  @override
  State<PredictionDetailPage> createState() => _PredictionDetailPageState();
}

class _PredictionDetailPageState extends State<PredictionDetailPage> {
  final _amount = TextEditingController();
  final _scroll = ScrollController();
  late Future<PredictionForm?> _formFuture;
  PredictionForm? _form;
  String? _selected;
  bool _submitting = false;
  bool _loading = true;
  bool _didSubmit = false;
  PredictionSubmissionResult? _result;
  final _resultNotice = NoticeChannel();
  bool get _lockedResult =>
      _result?.status == PredictionSubmissionStatus.unknown ||
      _result?.status == PredictionSubmissionStatus.success;

  @override
  void initState() {
    super.initState();
    _formFuture = _load();
  }

  Future<PredictionForm?> _load() async {
    try {
      final form = await widget.loadForm?.call();
      if (mounted) {
        _form = form;
        if (form?.minAmount case final minimum?) _amount.text = '$minimum';
      }
      return form;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _refresh() {
    if (_submitting || _lockedResult || _loading) return;
    setState(() {
      _form = null;
      _loading = true;
      _selected = null;
      _amount.clear();
      _result = null;
      _didSubmit = false;
      _formFuture = _load();
    });
    unawaited(_refreshAccountBalance());
  }

  double? _optionPercent(PredictionFormOption option) {
    if (option.percent case final percent?
        when percent.isFinite && percent >= 0 && percent <= 100) {
      return percent;
    }
    final matches = widget.item.options
        .where((item) => item.label == option.label)
        .toList();
    return matches.length == 1 ? matches.single.percent : null;
  }

  bool _matchesQuestion(PredictionForm form) =>
      form.question.trim() == widget.item.title.trim() &&
      form.options.isNotEmpty &&
      form.options.every(
        (option) => option.key.isNotEmpty && option.label.isNotEmpty,
      ) &&
      form.options.map((option) => option.key).toSet().length ==
          form.options.length &&
      form.options.map((option) => option.label).toSet().length ==
          form.options.length;

  bool _validAmount(PredictionForm form, int amount) =>
      amount > 0 &&
      (form.minAmount == null || amount >= form.minAmount!) &&
      (form.maxAmount == null || amount <= form.maxAmount!) &&
      (form.availableCoins == null || amount <= form.availableCoins!) &&
      (form.stepAmount == null ||
          (form.stepAmount! > 0 &&
              (amount - (form.minAmount ?? 0)) % form.stepAmount! == 0));

  bool get _ready {
    final form = _form;
    final amount = int.tryParse(_amount.text);
    return form != null &&
        form.canSubmit &&
        form.token.isNotEmpty &&
        _matchesQuestion(form) &&
        widget.submit != null &&
        !_submitting &&
        !_didSubmit &&
        form.options.any((option) => option.key == _selected) &&
        amount != null &&
        _validAmount(form, amount);
  }

  Future<void> _submit() async {
    if (!_ready) return;
    final l10n = context.l10n;
    final form = _form!;
    final amount = int.parse(_amount.text);
    final option = form.options.singleWhere(
      (option) => option.key == _selected,
    );
    setState(() {
      _submitting = true;
      _didSubmit = true;
    });
    PredictionSubmissionResult result;
    try {
      result = await widget
          .submit!(
            PredictionSubmission(
              formToken: form.token,
              optionKey: option.key,
              amount: amount,
            ),
          )
          .timeout(const Duration(seconds: 45));
    } catch (_) {
      if (!mounted) return;
      result = PredictionSubmissionResult(
        status: PredictionSubmissionStatus.unknown,
        message: l10n.predictionFormUnknownResult,
      );
    }
    if (mounted) {
      setState(() {
        _submitting = false;
        _result = result;
        if (result.updatedForm case final updated?) {
          _form = updated;
          _formFuture = Future.value(updated);
        }
      });
      _showResultNotice(result);
      unawaited(_refreshAccountBalance());
    }
  }

  Future<void> _refreshAccountBalance() async {
    try {
      await widget.refreshAccountBalance?.call();
    } catch (_) {
      // A balance refresh cannot change the verified participation result.
    }
  }

  void _showResultNotice(PredictionSubmissionResult result) {
    _resultNotice.hide();
    final theme = Theme.of(context);
    final color = result.status == PredictionSubmissionStatus.success
        ? Colors.green
        : result.status == PredictionSubmissionStatus.error
        ? theme.colorScheme.error
        : theme.colorScheme.primary;
    _resultNotice.show(
      Overlay.of(context),
      duration: const Duration(seconds: 5),
      notice: FloatingNotice(
        key: const ValueKey('predictionResultNotice'),
        icon: result.status == PredictionSubmissionStatus.success
            ? Icons.check_circle_outline
            : Icons.info_outline,
        iconColor: color,
        message: result.message,
      ),
    );
  }

  Future<void> _continueOfficial() async {
    try {
      await widget.continueOfficial?.call();
    } catch (_) {
      if (mounted) {
        _showResultNotice(
          PredictionSubmissionResult(
            status: PredictionSubmissionStatus.unknown,
            message: context.l10n.predictionFormUnknownResult,
          ),
        );
      }
    } finally {
      await _refreshAccountBalance();
    }
  }

  Future<void> _openOfficial() async {
    if (_result?.status == PredictionSubmissionStatus.unknown &&
        widget.continueOfficial != null) {
      await _continueOfficial();
    } else {
      await widget.openOfficial();
      await _refreshAccountBalance();
    }
  }

  @override
  void dispose() {
    _resultNotice.hide();
    _amount.dispose();
    _scroll.dispose();
    widget.disposeParticipation?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final child = PopScope(
      canPop: !_submitting,
      child: Scaffold(
        appBar: predictionBar(
          title: Text(l10n.predictionFormTitle),
          actions: [
            IconButton(
              tooltip: l10n.commonRefresh,
              onPressed: _submitting || _lockedResult || _loading
                  ? null
                  : _refresh,
              icon: const Icon(Icons.refresh),
            ),
            IconButton(
              tooltip: l10n.predictionSquareWebSubtitle,
              onPressed: _submitting ? null : _openOfficial,
              icon: const Icon(Icons.open_in_new),
            ),
          ],
        ),
        body: SafeArea(
          child: FutureBuilder<PredictionForm?>(
            future: _formFuture,
            builder: (context, state) {
              final form = state.data;
              final verified = form != null && _matchesQuestion(form);
              final options = verified ? form.options : null;
              final enabled =
                  verified && form.canSubmit && !_submitting && !_didSubmit;
              final amountValue = int.tryParse(_amount.text);
              final percentages =
                  options?.map(_optionPercent).whereType<double>().toList() ??
                  widget.item.options.map((option) => option.percent).toList();
              final highest = percentages.fold<double>(
                0,
                (highest, percent) => percent > highest ? percent : highest,
              );
              final amountDecoration = InputDecoration(
                border: const OutlineInputBorder(),
                suffixText: l10n.predictionFormCoins,
                errorText:
                    enabled &&
                        _amount.text.isNotEmpty &&
                        (amountValue == null ||
                            !_validAmount(form, amountValue))
                    ? l10n.predictionFormInvalidAmount
                    : null,
              );
              return ListView(
                controller: PlatformUtils.isDesktop ? _scroll : null,
                padding: EdgeInsets.all(PlatformUtils.isMobile ? 16 : 20),
                children: [
                  if (PlatformUtils.isMobile)
                    MobilePredictionCard(item: widget.item)
                  else
                    Card(
                      color: theme.colorScheme.surfaceContainerLow,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.item.status,
                              style: TextStyle(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              widget.item.title,
                              style: theme.textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              widget.item.metadata,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  if (state.connectionState != ConnectionState.done) ...[
                    const Center(child: GlassMotion.dots()),
                    const SizedBox(height: 12),
                    Text(l10n.predictionFormLoading),
                  ] else if (!verified || !form.canSubmit) ...[
                    _notice(
                      Icons.info_outline,
                      form?.blockReason ?? l10n.predictionFormUnavailable,
                    ),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    l10n.predictionFormChooseOption,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  if (options != null)
                    for (final option in options) ...[
                      Material(
                        key: ValueKey('predictionOption-${option.key}'),
                        color: _selected == option.key
                            ? theme.colorScheme.secondaryContainer
                            : theme.colorScheme.surfaceContainerLow,
                        shape: PlatformUtils.isMobile
                            ? RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                                side: BorderSide(
                                  color: _selected == option.key
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.outlineVariant
                                            .withValues(alpha: .5),
                                  width: _selected == option.key ? 1.4 : .7,
                                ),
                              )
                            : null,
                        borderRadius: PlatformUtils.isMobile
                            ? null
                            : BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: enabled
                              ? () => setState(() => _selected = option.key)
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      _selected == option.key
                                          ? Icons.radio_button_checked
                                          : Icons.radio_button_off,
                                      color: _selected == option.key
                                          ? theme.colorScheme.primary
                                          : theme.colorScheme.outline,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(child: Text(option.label)),
                                    if (_optionPercent(option)
                                        case final percent?) ...[
                                      const SizedBox(width: 16),
                                      Text(
                                        formatPredictionPercent(percent),
                                        key: ValueKey(
                                          'predictionPercent-${option.key}',
                                        ),
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: predictionOptionColor(
                                            percent,
                                            highest,
                                            theme.brightness,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (_optionPercent(option)
                                    case final percent?) ...[
                                  const SizedBox(height: 12),
                                  if (PlatformUtils.isMobile)
                                    GlassProgress(
                                      value: percent / 100,
                                      color: predictionOptionColor(
                                        percent,
                                        highest,
                                        theme.brightness,
                                      ),
                                      height: 6,
                                    )
                                  else
                                    LinearProgressIndicator(
                                      value: percent / 100,
                                      color: predictionOptionColor(
                                        percent,
                                        highest,
                                        theme.brightness,
                                      ),
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ]
                  else
                    for (final option in widget.item.options) ...[
                      ListTile(
                        title: Text(option.label),
                        trailing: Text('${option.percent.toStringAsFixed(0)}%'),
                      ),
                    ],
                  const SizedBox(height: 16),
                  Text(
                    l10n.predictionFormAmount,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _amount,
                    enabled: enabled,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                    decoration: PlatformUtils.isMobile
                        ? glassInput(context, amountDecoration)
                        : amountDecoration,
                  ),
                  if (verified) ...[
                    if (form.minAmount != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          l10n.predictionFormMinimum(form.minAmount!),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    if (form.maxAmount != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          l10n.predictionFormMaximum(form.maxAmount!),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    if (form.availableCoinsText.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          form.availableCoinsText,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    if (form.availableCoins != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          l10n.predictionFormAvailableCoins(
                            form.availableCoins!,
                          ),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    if (form.rules.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      Text(
                        l10n.predictionFormRules,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      for (final line in predictionRuleLines(form.rules))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            line,
                            style:
                                RegExp(r'^(结算规则|結算規則|参与规则|參與規則|规则说明|規則說明)$')
                                    .hasMatch(line)
                                ? theme.textTheme.titleSmall
                                : theme.textTheme.bodySmall,
                          ),
                        ),
                    ],
                  ],
                  if (_result?.status == PredictionSubmissionStatus.unknown &&
                      widget.continueOfficial != null) ...[
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      onPressed: _continueOfficial,
                      icon: const Icon(Icons.open_in_new),
                      label: Text(l10n.predictionFormContinueOfficial),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    key: const ValueKey('predictionSubmitButton'),
                    style: PlatformUtils.isMobile
                        ? FilledButton.styleFrom(
                            shape: const StadiumBorder(),
                            backgroundColor: theme.colorScheme.primaryContainer,
                            foregroundColor:
                                theme.colorScheme.onPrimaryContainer,
                            minimumSize: const Size.fromHeight(48),
                          )
                        : null,
                    onPressed: _ready ? _submit : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: _submitting
                          ? const SizedBox.square(
                              dimension: 20,
                              child: GlassMotion.ring(),
                            )
                          : Text(
                              _ready && amountValue != null
                                  ? l10n.predictionFormSubmitAmount(amountValue)
                                  : l10n.predictionFormSubmit,
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (state.connectionState == ConnectionState.done &&
                      !verified &&
                      form == null)
                    TextButton(
                      onPressed: _refresh,
                      child: Text(l10n.commonRefresh),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
    return PlatformUtils.isDesktop
        ? DesktopShortcutScope(
            page: .prediction,
            onRefresh: _refresh,
            onBackToTop: _scroll.animToTop,
            child: child,
          )
        : child;
  }

  Widget _notice(IconData icon, String text) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
