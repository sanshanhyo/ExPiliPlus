import 'dart:async';

import 'package:yuri/models/common/app_font_family.dart';
import 'package:yuri/pages/onboarding/guide_popup.dart';
import 'package:yuri/pages/rcmd/widgets/desktop_feed_layout.dart';
import 'package:yuri/pages/setting/desktop/desktop_setting_previews.dart';
import 'package:yuri/pages/setting/desktop/desktop_setting_surfaces.dart';
import 'package:yuri/pages/setting/desktop/desktop_shortcut_settings.dart';
import 'package:yuri/pages/setting/models/ex_features_settings.dart';
import 'package:yuri/pages/setting/pages/ai_comment_filter.dart';
import 'package:yuri/pages/setting/slide_color_picker.dart';
import 'package:yuri/pages/setting/widgets/app_font_family_dialog.dart';
import 'package:yuri/pages/setting/widgets/switch_item.dart';
import 'package:yuri/pages/sponsor_block/view.dart';
import 'package:yuri/pages/studio/studio_editor.dart';
import 'package:yuri/pages/sync_play/view.dart';
import 'package:yuri/services/ai_comment_filter_settings.dart';
import 'package:yuri/services/ojinjinnet_nano_model.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';
import 'package:yuri/utils/extension/get_ext.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// All choices use the same preference keys as the settings center. Opening
/// this step, including after an import, never normalizes or rewrites a value.
class OnboardingAppearance extends StatefulWidget {
  const OnboardingAppearance({super.key});

  @override
  State<OnboardingAppearance> createState() => _OnboardingAppearanceState();
}

class _OnboardingAppearanceState extends State<OnboardingAppearance> {
  late final _changes = GStorage.setting.watch();

  Future<void> _changeWeight(double position) async {
    await GStorage.setting.put(
      SettingBoxKey.appFontWeight,
      position.round() - 1,
    );
    Get.updateMyAppTheme();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _changes,
    builder: (context, _) {
      final l10n = context.l10n;
      final theme = Theme.of(context);
      final scale = Pref.defaultTextScale;
      final weight = Pref.appFontWeight;
      final density = DesktopFeedLayout.nearestDensity(Pref.recommendCardWidth);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          SettingsThemeChoices(key: ValueKey(Pref.themeType)),
          _Group(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      l10n.desktopSettingsAccentColor,
                      style: theme.textTheme.titleSmall,
                    ),
                    SettingsAccentChoices(
                      onCustom: () => showGuidePopup<void>(
                        context,
                        title: l10n.settingsCustomThemeColor,
                        builder: (context) => SlideColorPicker(
                          color:
                              Pref.customThemeColor ??
                              ColorScheme.of(context).primary,
                          onChanged: SettingsAccentChoices.applyCustomColor,
                        ),
                      ),
                      key: ValueKey((
                        Pref.dynamicColor,
                        Pref.customColor,
                        Pref.customThemeColor,
                      )),
                    ),
                  ],
                ),
              ),
              const _Rule(),
              InkWell(
                key: const ValueKey('onboarding-font'),
                onTap: () => showSettingsAppFontFamilyDialog(
                  context,
                  () {},
                  pickFont: (current) => showGuidePopup<AppFontFamily>(
                    context,
                    title: l10n.settingsAppFontTitle,
                    height: 510,
                    scrollable: false,
                    builder: (_) =>
                        AppFontFamilyDialog(value: current, embedded: true),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: Text(
                          l10n.settingsAppFont,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      Flexible(
                        child: Text(
                          Pref.appFontFamily.localizedLabel(l10n),
                          textAlign: TextAlign.end,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      const Icon(Icons.chevron_right, size: 18),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                child: Column(
                  children: [
                    _TypeSlider(
                      title: l10n.onboardingFontSize,
                      label: '${(scale * 100).round()}%',
                      value: scale.clamp(.8, 1.6),
                      min: .8,
                      max: 1.6,
                      divisions: 16,
                      onChanged: applyDesktopTextScale,
                    ),
                    _TypeSlider(
                      title: l10n.settingsAppFontWeight,
                      label: weight < 0
                          ? l10n.commonDefault
                          : FontWeight.values[weight].value.toString(),
                      value: (weight + 1).toDouble(),
                      min: 0,
                      max: FontWeight.values.length.toDouble(),
                      divisions: FontWeight.values.length,
                      onChanged: _changeWeight,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (PlatformUtils.isDesktop)
            _Feature(
              key: const ValueKey('onboarding-home-layout'),
              icon: Icons.grid_view_outlined,
              title: l10n.desktopSettingsHomeCardDensity,
              onTap: () => StudioButton.open(context),
            )
          else
            _Group(
              children: [
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 10,
                    children: [
                      Text(
                        l10n.desktopSettingsHomeCardDensity,
                        style: theme.textTheme.titleSmall,
                      ),
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 300),
                          child: SettingsDensitySample(
                            density: density,
                            isList: false,
                          ),
                        ),
                      ),
                      DesktopSettingChoice<DesktopFeedDensity>(
                        items: [
                          for (final value in DesktopFeedDensity.values)
                            (value, value.label(context)),
                        ],
                        value: density,
                        onSelected: (density) => unawaited(
                          GStorage.setting.put(
                            SettingBoxKey.recommendCardWidth,
                            density.cardWidth,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (PlatformUtils.isMobile) ...[
                  const _Rule(),
                  SetSwitchItem(
                    title: l10n.onboardingLargeScreenOptimization,
                    subtitle: l10n.onboardingLargeScreenOptimizationDescription,
                    setKey: SettingBoxKey.optTabletNav,
                    defaultVal: true,
                  ),
                ],
              ],
            ),
        ],
      );
    },
  );
}

class _TypeSlider extends StatelessWidget {
  const _TypeSlider({
    required this.title,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String title;
  final String label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final slider = Slider(
      min: min,
      max: max,
      divisions: divisions,
      value: value,
      onChanged: onChanged,
      semanticFormatterCallback: (_) => label,
    );
    final readout = Text(
      label,
      textAlign: TextAlign.end,
      style: theme.textTheme.labelMedium?.copyWith(
        color: theme.colorScheme.primary,
      ),
    );
    final caption = Text(title, style: theme.textTheme.bodyMedium);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <
            MediaQuery.textScalerOf(context).scale(325)) {
          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: caption),
                  Flexible(child: readout),
                ],
              ),
              slider,
            ],
          );
        }
        return Row(
          children: [
            SizedBox(width: 110, child: caption),
            Expanded(child: slider),
            SizedBox(width: 70, child: readout),
          ],
        );
      },
    );
  }
}

class OnboardingFeatures extends StatefulWidget {
  const OnboardingFeatures({super.key, this.model});

  final OjinjinNanoModel? model;

  @override
  State<OnboardingFeatures> createState() => _OnboardingFeaturesState();
}

class _OnboardingFeaturesState extends State<OnboardingFeatures> {
  late final _model = widget.model ?? OjinjinNanoModel.instance;
  late final _install = _NanoInstall.forModel(_model);
  late final _updates = Listenable.merge([
    _model,
    _install,
    AiCommentFilterSettings.revision,
  ]);

  @override
  void initState() {
    super.initState();
    unawaited(_model.refresh());
  }

  Future<void> _open(String title, Widget child) => showGuidePopup<void>(
    context,
    title: title,
    width: 550,
    height: 560,
    scrollable: false,
    builder: (_) => child,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        _Feature(
          key: const ValueKey('onboarding-sponsor'),
          icon: Icons.skip_next_rounded,
          title: l10n.settingsSponsorBlock,
          onTap: () =>
              _open(l10n.settingsSponsorBlock, const _SponsorPreferences()),
        ),
        ListenableBuilder(
          listenable: _updates,
          builder: (context, _) => _buildAi(context),
        ),
        if (PlatformUtils.isDesktop)
          _Feature(
            key: const ValueKey('onboarding-shortcuts'),
            icon: Icons.keyboard_alt_outlined,
            title: l10n.desktopSettingsShortcutsCategory,
            onTap: () => _open(
              l10n.desktopSettingsShortcutsCategory,
              const _ShortcutPreferences(),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            l10n.onboardingMoreFeatures,
            style: theme.textTheme.titleSmall,
          ),
        ),
        _Group(
          children: [
            SetSwitchItem(
              key: const ValueKey('onboarding-antifraud'),
              title: l10n.settingsCommentAntifraud,
              subtitle: l10n.settingsCommentAntifraudDescription,
              setKey: SettingBoxKey.enableCommAntifraud,
              leading: const Icon(Icons.shield_outlined),
            ),
            const _Rule(),
            ListTile(
              key: const ValueKey('onboarding-sync'),
              leading: const Icon(Icons.groups_2_outlined),
              title: Text(l10n.syncPlayTitle),
              subtitle: Text(
                l10n.onboardingSyncCredit,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _open(
                l10n.syncPlayTitle,
                const SyncPlayPage(embedded: true, showHeader: false),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAi(BuildContext context) {
    final l10n = context.l10n;
    final supported = _model.isSupported;
    final busy = _model.isDownloading || _install.busy;
    final enabled = _model.isAvailable && AiCommentFilterSettings.enabled;
    final failed =
        _install.failed ||
        _model.error != null &&
            _model.error != OjinjinNanoModelError.cancelled &&
            _model.error != OjinjinNanoModelError.saveFailed;
    final message = switch ((supported, busy, failed && !enabled)) {
      (false, _, _) => l10n.onboardingAiNotSupported,
      (_, true, _) => l10n.aiCommentFilterDownloading,
      (_, _, true) => l10n.aiCommentFilterDownloadError,
      _ => null,
    };
    return _Feature(
      key: const ValueKey('onboarding-ai'),
      icon: Icons.auto_awesome_outlined,
      title: l10n.onboardingAiTitle,
      credit: l10n.onboardingAiCredit,
      note: message,
      onTap: enabled && !busy
          ? () => _open(
              l10n.onboardingAiTitle,
              AiCommentFilterPage(model: _model, embedded: true),
            )
          : null,
      action: busy
          ? Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.square(
                  dimension: 36,
                  child: CircularProgressIndicator(
                    key: const ValueKey('onboarding-ai-ring'),
                    strokeWidth: 2.5,
                    value: _model.progress,
                    semanticsLabel: l10n.aiCommentFilterDownloading,
                  ),
                ),
                IconButton(
                  key: const ValueKey('onboarding-ai-cancel'),
                  onPressed: _install.cancel,
                  tooltip: l10n.commonCancel,
                  icon: const Icon(Icons.stop_rounded, size: 18),
                ),
              ],
            )
          : !supported
          ? const SizedBox.shrink()
          : enabled
          ? const Icon(Icons.check_circle_rounded)
          : IconButton.filledTonal(
              key: const ValueKey('onboarding-ai-request'),
              icon: Icon(
                _model.isAvailable
                    ? Icons.power_settings_new_rounded
                    : failed
                    ? Icons.refresh_rounded
                    : Icons.download_rounded,
              ),
              tooltip: _model.isAvailable
                  ? l10n.aiCommentFilterEnabled
                  : l10n.onboardingAiDownload,
              onPressed: _install.start,
            ),
    );
  }
}

/// One pending activation per model. Navigating away drops only the listener,
/// not the transfer or the verification/activation that follows it.
class _NanoInstall extends ChangeNotifier {
  _NanoInstall._(this.model);

  static final _tasks = Expando<_NanoInstall>();
  static _NanoInstall forModel(OjinjinNanoModel model) =>
      _tasks[model] ??= _NanoInstall._(model);

  final OjinjinNanoModel model;
  bool busy = false;
  bool failed = false;
  bool _cancelled = false;

  Future<void> start() async {
    if (busy || !model.isSupported || model.isDownloading) return;
    final revision = AiCommentFilterSettings.revision.value;
    final stored = GStorage.setting.get(AiCommentFilterSettings.enabledKey);
    busy = true;
    _cancelled = false;
    failed = false;
    notifyListeners();
    try {
      if (!model.isAvailable) await model.download();
      if (_cancelled ||
          model.error == OjinjinNanoModelError.cancelled &&
              !model.isAvailable) {
        return;
      }
      if (!model.isAvailable) {
        failed = true;
      } else if (GStorage.setting.isOpen &&
          AiCommentFilterSettings.revision.value == revision &&
          GStorage.setting.get(AiCommentFilterSettings.enabledKey) == stored) {
        await AiCommentFilterSettings.setEnabled(true, model: model);
      }
    } catch (_) {
      failed = !_cancelled;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  void cancel() {
    _cancelled = true;
    model.cancelDownload();
  }
}

/// Keep server management on top of this editor, inside the same guide popup.
class _SponsorPreferences extends StatelessWidget {
  const _SponsorPreferences();

  @override
  Widget build(BuildContext context) => Navigator(
    onGenerateRoute: (_) => MaterialPageRoute<void>(
      builder: (_) => const SponsorBlockPage(embedded: true),
    ),
  );
}

class _ShortcutPreferences extends StatelessWidget {
  const _ShortcutPreferences();

  @override
  Widget build(BuildContext context) {
    final entries = desktopShortcutSettingsEntries(context);
    return ValueListenableBuilder(
      valueListenable: DesktopShortcutBindings.revision,
      builder: (context, _, _) => ListView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        children: [
          SetSwitchItem(
            title: context.l10n.settingsKeyboardControls,
            setKey: SettingBoxKey.keyboardControl,
            defaultVal: true,
          ),
          for (final (index, entry) in entries.indexed) ...[
            if (index == 0 || entries[index - 1].group != entry.group)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
                child: Text(
                  entry.group,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: ColorScheme.of(context).primary,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Text(entry.title),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(child: entry.builder(context)),
                      if (entry.isModified())
                        IconButton(
                          onPressed: () => entry.restoreFrom(context),
                          tooltip: context.l10n.desktopSettingsRestoreItem,
                          icon: const Icon(Icons.restart_alt_rounded),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature({
    super.key,
    required this.icon,
    required this.title,
    this.credit,
    required this.onTap,
    this.action,
    this.note,
  });

  final IconData icon;
  final String title;
  final String? credit;
  final String? note;
  final VoidCallback? onTap;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return _Group(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: LayoutBuilder(
              builder: (context, constraints) => Row(
                spacing: 12,
                children: [
                  if (constraints.maxWidth >= 264)
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: colors.primaryContainer,
                      foregroundColor: colors.onPrimaryContainer,
                      child: Icon(icon, size: 21),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (credit case final value?)
                          Text(
                            value,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              height: 1.4,
                            ),
                          ),
                        if (note != null)
                          Text(
                            note!,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconTheme.merge(
                    data: IconThemeData(color: colors.primary),
                    child: action ?? const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return Material(
      color: colors.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .64)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule();
  @override
  Widget build(BuildContext context) =>
      const Divider(height: 1, indent: 14, endIndent: 14);
}
