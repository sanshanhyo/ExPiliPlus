import 'package:yuri/common/widgets/button/desktop_back_button.dart';
import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/pages/setting/pages/mobile_tools.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/common/widgets/glass_routes.dart';

import 'dart:async';

import 'package:yuri/pages/setting/desktop/desktop_settings_navigator.dart';
import 'package:yuri/pages/setting/models/model.dart';
import 'package:yuri/pages/setting/widgets/slider_dialog.dart';
import 'package:yuri/services/ai_comment_filter_settings.dart';
import 'package:yuri/services/ai_comment_scanner.dart';
import 'package:yuri/services/ojinjinnet_nano_model.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

NormalModel aiCommentFilterSetting(BuildContext context) => NormalModel(
  desktopId: 'aiCommentFilter',
  title: context.l10n.aiCommentFilterTitle,
  leading: const Icon(Icons.filter_alt_outlined),
  getTrailing: (_) => const Icon(Icons.chevron_right),
  onTap: (context, _) {
    final settings = DesktopSettingsNavigator.maybeOf(context);
    if (settings == null) {
      MobilePageRoute.openBuilder<void>(() => const AiCommentFilterPage());
    } else {
      settings.push<void>(
        context.l10n.aiCommentFilterTitle,
        (_) => const AiCommentFilterPage(),
        hasOwnTitle: true,
      );
    }
  },
);

class AiCommentFilterPage extends StatefulWidget {
  const AiCommentFilterPage({
    super.key,
    this.model,
    this.hiddenCount,
    this.embedded = false,
  });

  final bool embedded;

  final OjinjinNanoModel? model;
  final ValueListenable<int>? hiddenCount;

  @override
  State<AiCommentFilterPage> createState() => _AiCommentFilterPageState();
}

class _AiCommentFilterPageState extends State<AiCommentFilterPage> {
  late final OjinjinNanoModel _model =
      widget.model ?? OjinjinNanoModel.instance;
  late final ValueListenable<int> _hiddenCount =
      widget.hiddenCount ?? AiCommentScanner.instance.hiddenCount;
  late final Listenable _changes = Listenable.merge([
    _model,
    AiCommentFilterSettings.revision,
    _hiddenCount,
  ]);

  @override
  void initState() {
    super.initState();
    unawaited(_model.refresh());
  }

  Future<void> _selectThreshold() async {
    final selected = await showGlassDialog<double>(
      context: context,
      builder: (context) => SliderDialog(
        title: Text(context.l10n.aiCommentFilterThreshold),
        value: AiCommentFilterSettings.threshold,
        min: 0,
        max: 1,
        divisions: 100,
        precise: 2,
      ),
    );
    if (selected != null) {
      await AiCommentFilterSettings.setThreshold(selected);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.embedded
        ? null
        : toolAppBar(
            leading: DesktopBackButton.leading(context),
            title: Text(context.l10n.aiCommentFilterTitle),
          ),
    body: AnimatedBuilder(
      animation: _changes,
      builder: (context, _) {
        final l10n = context.l10n;
        final canEnable = _model.isSupported && _model.isAvailable;
        final rows = <Widget>[
          ListTile(
            key: const ValueKey('ai-comment-model-download'),
            leading: const Icon(Icons.download_outlined),
            title: Text(l10n.aiCommentFilterDownload),
            subtitle: Text(
              !_model.isSupported
                  ? l10n.aiCommentFilterUnsupported
                  : _model.isAvailable
                  ? l10n.aiCommentFilterModelReady
                  : _model.isDownloading
                  ? l10n.aiCommentFilterDownloading
                  : _model.error != null &&
                        _model.error != OjinjinNanoModelError.cancelled
                  ? l10n.aiCommentFilterDownloadError
                  : l10n.aiCommentFilterModelMissing,
            ),
            trailing: _model.isDownloading
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox.square(
                        dimension: 24,
                        child: CircularProgressIndicator(
                          value: _model.progress,
                          strokeWidth: 2,
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.commonCancel,
                        onPressed: _model.cancelDownload,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  )
                : Icon(
                    _model.isAvailable
                        ? Icons.check_circle_outline
                        : Icons.download_outlined,
                  ),
            onTap:
                _model.isSupported &&
                    !_model.isAvailable &&
                    !_model.isDownloading
                ? _model.download
                : null,
          ),
          SwitchListTile(
            key: const ValueKey('ai-comment-enable'),
            secondary: const Icon(Icons.smart_toy_outlined),
            title: Text(l10n.aiCommentFilterEnabled),
            value: canEnable && AiCommentFilterSettings.enabled,
            onChanged: canEnable
                ? (value) => AiCommentFilterSettings.setEnabled(
                    value,
                    model: _model,
                  )
                : null,
          ),
          ListTile(
            key: const ValueKey('ai-comment-threshold'),
            leading: const Icon(Icons.tune),
            title: Text(l10n.aiCommentFilterThreshold),
            subtitle: Text(l10n.aiCommentFilterThresholdDescription),
            trailing: Text(
              AiCommentFilterSettings.threshold.toStringAsFixed(2),
            ),
            onTap: _selectThreshold,
          ),
          SwitchListTile(
            key: const ValueKey('ai-comment-scan-replies'),
            secondary: const Icon(Icons.forum_outlined),
            title: Text(l10n.aiCommentFilterScanReplies),
            value: AiCommentFilterSettings.scanReplies,
            onChanged: AiCommentFilterSettings.setScanReplies,
          ),
          ValueListenableBuilder<int>(
            valueListenable: _hiddenCount,
            builder: (context, count, _) => ListTile(
              key: const ValueKey('ai-comment-hidden-count'),
              leading: const Icon(Icons.bar_chart),
              title: Text(l10n.aiCommentFilterStatistics),
              subtitle: Text(l10n.aiCommentFilterHiddenCount(count)),
            ),
          ),
        ];
        return ListView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewPaddingOf(context).bottom + 24,
          ),
          children: PlatformUtils.isMobile
              ? [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: ToolGroup(children: rows.take(2).toList()),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: ToolGroup(children: rows.skip(2).toList()),
                  ),
                ]
              : rows,
        );
      },
    ),
  );
}
