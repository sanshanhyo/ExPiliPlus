import 'package:get/get.dart' show Get, GetNavigation;
import 'package:yuri/common/widgets/desktop_side_panel.dart';

import 'dart:async';

import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/pages/prediction/mobile_prediction.dart';

import 'package:yuri/models/prediction/prediction_snapshot.dart';
import 'package:yuri/models/prediction/prediction_form.dart';
import 'package:yuri/pages/main/widgets/desktop_shortcut_help.dart';
import 'package:yuri/pages/prediction/detail_view.dart';
import 'package:yuri/pages/prediction/option_style.dart';
import 'package:yuri/router/desktop_page_route.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/extension/scroll_controller_ext.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

class PredictionPage extends StatefulWidget {
  const PredictionPage({
    super.key,
    required this.source,
    required this.load,
    required this.openOfficial,
    required this.openQuestion,
    this.loadMore,
    this.disposeLoader,
    this.loadForm,
    this.submit,
    this.disposeParticipation,
    this.continueOfficial,
    this.refreshAccountBalance,
  });
  final Uri source;
  final Future<PredictionSnapshot> Function(Uri source) load;
  final void Function(Uri source) openOfficial;
  final FutureOr<void> Function(Uri source, String question, int loadedCount)
  openQuestion;
  final Future<PredictionSnapshot> Function()? loadMore;
  final VoidCallback? disposeLoader;
  final Future<PredictionForm> Function(PredictionItem item, int loadedCount)?
  loadForm;
  final Future<PredictionSubmissionResult> Function(PredictionSubmission)?
  submit;
  final VoidCallback? disposeParticipation;
  final Future<void> Function()? continueOfficial;
  final Future<void> Function()? refreshAccountBalance;

  @override
  State<PredictionPage> createState() => _PredictionPageState();
}

class _PredictionPageState extends State<PredictionPage> {
  final _scroll = ScrollController();
  late Future<PredictionSnapshot> _snapshot;
  bool _pending = true;
  bool _pendingMore = false;
  bool _moreFailed = false;
  PredictionSnapshot? _data;

  void _openDetail(PredictionItem item, int loadedCount) {
    Widget buildDetail() => PredictionDetailPage(
      item: item,
      loadForm: widget.loadForm == null
          ? null
          : () => widget.loadForm!(item, loadedCount),
      submit: widget.submit,
      disposeParticipation: widget.disposeParticipation,
      continueOfficial: widget.continueOfficial,
      refreshAccountBalance: widget.refreshAccountBalance,
      openOfficial: () =>
          widget.openQuestion(widget.source, item.title, loadedCount),
    );
    final panel = DesktopSidePanelScope.maybeOf(context);
    if (panel != null) {
      panel.push<void>((_) => buildDetail());
      return;
    }
    Navigator.of(context).push(
      PlatformUtils.isDesktop
          ? DesktopPageRoute<void>(page: buildDetail)
          : MobilePageRoute<void>(page: buildDetail),
    );
  }

  @override
  void initState() {
    super.initState();
    _snapshot = _load();
  }

  Future<PredictionSnapshot> _load() async {
    try {
      final snapshot = await widget.load(widget.source);
      _data = snapshot;
      return snapshot;
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  void _refresh() {
    if (_pending || _pendingMore) return;
    setState(() {
      _pending = true;
      _moreFailed = false;
      _data = null;
      _snapshot = _load();
    });
  }

  Future<void> _loadMore() async {
    final loadMore = widget.loadMore;
    if (loadMore == null ||
        _pending ||
        _pendingMore ||
        _data?.hasMore != true) {
      return;
    }
    setState(() {
      _pendingMore = true;
      _moreFailed = false;
    });
    try {
      final next = await loadMore();
      if (mounted) setState(() => _data = _data!.merge(next));
    } catch (_) {
      if (mounted) setState(() => _moreFailed = true);
    } finally {
      if (mounted) setState(() => _pendingMore = false);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    widget.disposeLoader?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final child = Scaffold(
      appBar: predictionBar(
        context: context,
        title: DesktopExpandableTitle(
          onExpand: DesktopSidePanelScope.maybeOf(context) == null
              ? null
              : () => Get.offNamed<void>(
                  '/prediction',
                  parameters: {
                    'url': widget.source.toString(),
                    'fullscreen': '1',
                  },
                  preventDuplicates: false,
                ),
          child: Text(l10n.predictionSquareTitle),
        ),
        actions: [
          IconButton(
            tooltip: l10n.commonRefresh,
            onPressed: _pending || _pendingMore ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: l10n.predictionSquareWebSubtitle,
            onPressed: () => widget.openOfficial(widget.source),
            icon: const Icon(Icons.open_in_new),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<PredictionSnapshot>(
          future: _snapshot,
          builder: (context, state) {
            if (state.connectionState != ConnectionState.done) {
              return const Center(child: GlassMotion.dots());
            }
            if (!state.hasData) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n.predictionSquareLoadFailed,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: _refresh,
                        child: Text(l10n.commonRefresh),
                      ),
                      FilledButton(
                        onPressed: () => widget.openOfficial(widget.source),
                        child: Text(l10n.predictionSquareWebSubtitle),
                      ),
                    ],
                  ),
                ),
              );
            }
            final snapshot = _data ?? state.data!;
            return ListView.builder(
              controller: PlatformUtils.isDesktop ? _scroll : null,
              padding: const EdgeInsets.all(12),
              itemCount: snapshot.items.length + 1,
              itemBuilder: (context, index) {
                if (index == snapshot.items.length) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        if (_moreFailed) Text(l10n.predictionSquareMoreFailed),
                        if (_pendingMore)
                          const GlassMotion.dots()
                        else if (!snapshot.hasMore)
                          Text(l10n.predictionSquareNoMore)
                        else if (widget.loadMore != null)
                          TextButton(
                            onPressed: _loadMore,
                            child: Text(l10n.predictionSquareLoadMore),
                          ),
                      ],
                    ),
                  );
                }
                final item = snapshot.items[index];
                if (PlatformUtils.isMobile) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(4, 2, 4, 12),
                    child: MobilePredictionCard(
                      item: item,
                      onOpen: () => _openDetail(item, snapshot.items.length),
                    ),
                  );
                }
                final highest = item.options.fold<double>(
                  0,
                  (highest, option) =>
                      option.percent > highest ? option.percent : highest,
                );
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InkWell(
                          onTap: () => _openDetail(item, snapshot.items.length),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(
                              item.title,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.status,
                          style: TextStyle(color: theme.colorScheme.primary),
                        ),
                        const SizedBox(height: 4),
                        Text(item.metadata, style: theme.textTheme.bodySmall),
                        const SizedBox(height: 12),
                        for (final option in item.options) ...[
                          Row(
                            children: [
                              if (option.isCorrect) ...[
                                Icon(
                                  Icons.check_circle_outline,
                                  size: 18,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Expanded(child: Text(option.label)),
                              Text(
                                formatPredictionPercent(option.percent),
                                style: TextStyle(
                                  color: predictionOptionColor(
                                    option.percent,
                                    highest,
                                    theme.brightness,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                            value: option.percent / 100,
                            color: predictionOptionColor(
                              option.percent,
                              highest,
                              theme.brightness,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (item.hasMoreOptions)
                          Text(
                            l10n.predictionSquareMoreOptions,
                            style: theme.textTheme.bodySmall,
                          ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: IconButton.filledTonal(
                            onPressed: () =>
                                _openDetail(item, snapshot.items.length),
                            icon: const Icon(
                              Icons.how_to_vote_outlined,
                              size: 18,
                            ),
                            tooltip: l10n.predictionFormOpenDetail,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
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
}
