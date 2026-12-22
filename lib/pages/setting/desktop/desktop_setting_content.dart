import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/models/common/enum_with_label.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_setting_previews.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_setting_surfaces.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_settings_catalog.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:material_ui/material_ui.dart';

class DesktopSettingContent extends StatefulWidget {
  const DesktopSettingContent({
    super.key,
    required this.category,
    required this.rowKey,
    this.revealedEntryId,
    this.revealRevision = 0,
  });

  final DesktopSettingsCategory category;
  final Key Function(String id) rowKey;
  final String? revealedEntryId;
  final int revealRevision;

  @override
  State<DesktopSettingContent> createState() => _DesktopSettingContentState();
}

class _DesktopSettingContentState extends State<DesktopSettingContent> {
  final _adjustment = ValueNotifier<DesktopSettingAdjustment?>(null);
  var _showAdvanced = false;
  var _restoring = false;

  bool get _revealsAdvanced {
    final target = widget.revealedEntryId;
    return target != null &&
        widget.category.sections.any(
          (section) => section.entries.any(
            (entry) => entry.id == target && entry.isAdvanced,
          ),
        );
  }

  @override
  void initState() {
    super.initState();
    _showAdvanced = _revealsAdvanced;
  }

  @override
  void didUpdateWidget(DesktopSettingContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.category.id != widget.category.id) {
      _showAdvanced = _revealsAdvanced;
    } else if ((oldWidget.revealedEntryId != widget.revealedEntryId ||
            oldWidget.revealRevision != widget.revealRevision) &&
        _revealsAdvanced) {
      _showAdvanced = true;
    }
  }

  @override
  void dispose() {
    _adjustment.dispose();
    super.dispose();
  }

  Future<void> _restoreCategory() async {
    final l10n = context.l10n;
    final category = widget.category;
    final confirmed = await showGlassDialog<bool>(
      context: context,
      animationStyle: desktopPopupAnimationStyle(context),
      builder: (context) => AlertDialog(
        title: Text(l10n.desktopSettingsRestoreCategory),
        content: Text(l10n.desktopSettingsRestoreCategoryConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.settingsReset),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _restoring = true);
    try {
      var needsRestart = false;
      if (category.restoreAll case final restore?) {
        await restore();
      } else {
        for (final section in category.sections) {
          for (final entry in section.entries.where(
            (entry) => entry.isModified,
          )) {
            if (!mounted) return;
            await entry.restoreDefault(context, notifyRestart: false);
            needsRestart |= entry.requiresRestart;
          }
        }
      }
      if (mounted && needsRestart) showDesktopSettingsRestartNotice(context);
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  List<Widget> _groupedSections(
    List<DesktopSettingsSection> sections, {
    required bool advanced,
  }) {
    return [
      for (final section in sections)
        if (section.entries
                .where((entry) => entry.isAdvanced == advanced)
                .toList()
            case final entries when entries.isNotEmpty)
          Column(
            spacing: 8,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DesktopSettingSectionHeading(
                title: section.title,
                icon: switch (section.id) {
                  'tools' => Icons.auto_awesome_outlined,
                  'smartSkip' => Icons.skip_next_outlined,
                  'commentEnhancement' => Icons.chat_bubble_outline,
                  _ => null,
                },
              ),
              if (section.id == 'playerLayout')
                const DesktopPlaybackSettingsPreview(),
              if (section.id == 'danmakuDisplay')
                DesktopDanmakuSettingsPreview(adjustment: _adjustment),
              DesktopSettingCard(
                children: [
                  for (final entry in entries)
                    DesktopSettingRow(
                      key: widget.rowKey(entry.id),
                      entry: entry,
                      enhanced:
                          widget.category.id ==
                          DesktopSettingsCategoryId.enhancements,
                      onPreview: (value) => _adjustment.value = value == null
                          ? null
                          : (id: entry.id, value: value),
                      onUpdated: () => setState(() {}),
                    ),
                ],
              ),
            ],
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sections = widget.category.sections;
    final primary = _groupedSections(sections, advanced: false);
    final advanced = _groupedSections(sections, advanced: true);
    final modified = sections.any(
      (section) => section.entries.any((entry) => entry.isModified),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 17,
      children: [
        ...primary,
        if (advanced.isNotEmpty)
          Column(
            spacing: 12,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DesktopSettingCard(
                children: [
                  Semantics(
                    expanded: _showAdvanced,
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.tune_rounded, size: 18),
                      title: Text(l10n.desktopSettingsAdvanced),
                      trailing: Icon(
                        _showAdvanced
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                      ),
                      onTap: () =>
                          setState(() => _showAdvanced = !_showAdvanced),
                    ),
                  ),
                ],
              ),
              if (_showAdvanced)
                DesktopMotionEntrance(
                  alignment: Alignment.topCenter,
                  child: Column(
                    spacing: 17,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: advanced,
                  ),
                ),
            ],
          ),
        if (modified || _restoring)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: _restoring ? null : _restoreCategory,
              icon: const Icon(Icons.restart_alt, size: 17),
              label: Text(l10n.desktopSettingsRestoreCategory),
            ),
          ),
      ],
    );
  }
}

class DesktopSettingRow extends StatefulWidget {
  const DesktopSettingRow({
    super.key,
    required this.entry,
    this.enhanced = false,
    this.onPreview,
    this.onUpdated,
  });

  final DesktopSettingsEntry entry;
  final bool enhanced;
  final ValueChanged<double?>? onPreview;
  final VoidCallback? onUpdated;

  @override
  State<DesktopSettingRow> createState() => _DesktopSettingRowState();
}

class _DesktopSettingRowState extends State<DesktopSettingRow> {
  var _restoring = false;

  void _refresh() {
    if (mounted) {
      setState(() {});
      widget.onUpdated?.call();
    }
  }

  Future<void> _restore() async {
    setState(() => _restoring = true);
    try {
      await widget.entry.restoreDefault(context);
    } finally {
      _restoring = false;
      _refresh();
    }
  }

  Widget? _restoreButton() {
    if (!widget.entry.isModified && !_restoring) return null;
    return IconButton(
      visualDensity: VisualDensity.compact,
      onPressed: _restoring ? null : _restore,
      tooltip: context.l10n.desktopSettingsRestoreItem,
      icon: const Icon(Icons.restart_alt_rounded, size: 17),
    );
  }

  Widget _groupedControl(
    Widget control, {
    String? subtitle,
    Widget? trailing,
    bool showIcon = false,
  }) {
    final theme = Theme.of(context);
    final model = widget.entry.model;
    final restore = _restoreButton();
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 11, 13, 12),
      child: Column(
        spacing: 9,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 9,
            children: [
              if (showIcon && model?.leading != null)
                IconTheme(
                  data: IconThemeData(
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                  child: model!.leading!,
                ),
              Expanded(child: _description(subtitle)),
              ?restore,
              ?trailing,
            ],
          ),
          control,
        ],
      ),
    );
  }

  Widget _description(String? subtitle) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(
          widget.entry.model?.effectiveTitle ?? widget.entry.title,
          style: theme.textTheme.titleSmall,
        ),
        if (subtitle case final subtitle? when subtitle.isNotEmpty)
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }

  Widget _buildInlineWidget(Widget control) => LayoutBuilder(
    builder: (context, constraints) {
      final entry = widget.entry;
      final inset = MediaQuery.textScalerOf(context).scale(24);
      if (constraints.maxWidth < 282 + inset) {
        return _groupedControl(
          Align(alignment: AlignmentDirectional.centerStart, child: control),
          subtitle: entry.subtitle,
        );
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(15, 8, 13, 8),
        child: Row(
          spacing: 8,
          children: [
            Expanded(child: _description(entry.subtitle)),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: (constraints.maxWidth * .48).clamp(120, 210),
              ),
              child: control,
            ),
            ?_restoreButton(),
          ],
        ),
      );
    },
  );

  Widget _buildPopup(PopupModel<EnumWithLabel> model) {
    final options = model.items.toList();
    final current = model.value();
    if (options.length > 1 && options.length <= 4) {
      return _groupedControl(
        DesktopSettingChoice<EnumWithLabel>(
          items: [for (final item in options) (item, model.labelFor(item))],
          value: current,
          onSelected: (selection) {
            if (selection != current) model.select(selection, _refresh);
          },
        ),
      );
    }
    return _withRestore(model.widget);
  }

  Widget _withRestore(Widget child) {
    final restore = _restoreButton();
    if (restore == null) return child;
    return Row(
      children: [
        Expanded(child: child),
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 7),
          child: restore,
        ),
      ],
    );
  }

  Widget _buildLegacySwitch(SettingsModel model, SwitchModel item) {
    final value = GStorage.setting.get(
      item.setKey,
      defaultValue: item.defaultVal,
    );
    return _withRestore(
      KeyedSubtree(key: ValueKey((item.setKey, value)), child: model.widget),
    );
  }

  Widget _buildNormal(NormalModel model) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final restore = _restoreButton();
    final open = model.onTap;
    final trailing = model.getTrailing?.call(theme);
    final subtitle = model.effectiveSubtitle;
    return ListTile(
      visualDensity: VisualDensity.compact,
      minTileHeight: 46,
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 3),
      minLeadingWidth: 20,
      leading: model.leading == null
          ? null
          : IconTheme(
              data: IconThemeData(
                size: 19,
                color: widget.enhanced
                    ? colors.primary
                    : colors.onSurfaceVariant,
              ),
              child: model.leading!,
            ),
      title: Text(
        model.effectiveTitle,
        style: model.titleStyle ?? theme.textTheme.titleSmall,
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
      trailing: restore != null || trailing != null || open != null
          ? Row(
              spacing: 4,
              mainAxisSize: MainAxisSize.min,
              children: [
                ?restore,
                if (trailing != null)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 105),
                    child: trailing,
                  )
                else if (open != null)
                  Icon(
                    Icons.chevron_right,
                    size: 17,
                    color: colors.onSurfaceVariant,
                  ),
              ],
            )
          : null,
      onTap: open == null ? null : () => open(context, _refresh),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final model = entry.model;
    final openLegacy = model is NormalModel ? model.onTap : null;
    final preference = desktopSettingPreference(
      id: entry.id,
      title: entry.title,
      onChanged: _refresh,
      onRestart: () {
        if (mounted) showDesktopSettingsRestartNotice(context);
        _refresh();
      },
      onOpenLegacy: openLegacy == null
          ? null
          : () => openLegacy(context, _refresh),
      onPreview: widget.onPreview,
    );
    if (preference != null) {
      return _groupedControl(
        preference,
        subtitle: entry.id == 'customColor'
            ? model?.effectiveSubtitle ?? entry.subtitle
            : null,
        showIcon: widget.enhanced,
      );
    }
    if (entry.builder case final builder?) {
      return _buildInlineWidget(builder(context));
    }
    final theme = Theme.of(context);
    return ListTileTheme(
      data: ListTileTheme.of(context).copyWith(
        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 3),
        minLeadingWidth: 20,
        minTileHeight: 46,
        visualDensity: VisualDensity.compact,
        iconColor: widget.enhanced
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant,
      ),
      child: switch (model) {
        NormalModel() => _buildNormal(model),
        PopupModel() => _buildPopup(model),
        SwitchModel() => _buildLegacySwitch(model, model),
        SplitModel(:final switchModel) => _buildLegacySwitch(
          model,
          switchModel,
        ),
        null => _groupedControl(
          const SizedBox.shrink(),
          subtitle: entry.subtitle,
        ),
      },
    );
  }
}
