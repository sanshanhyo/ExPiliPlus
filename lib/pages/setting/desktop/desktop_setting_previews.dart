import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/scale_app.dart';
import 'package:ex_piliplus/models/common/desktop_sidebar_shortcut.dart';
import 'package:ex_piliplus/models/common/home_tab_type.dart';
import 'package:ex_piliplus/models/common/nav_bar_config.dart';
import 'package:ex_piliplus/models/common/rcmd_source.dart';
import 'package:ex_piliplus/models/common/theme/theme_color_type.dart';
import 'package:ex_piliplus/models/common/theme/theme_type.dart';
import 'package:ex_piliplus/pages/rcmd/widgets/desktop_feed_layout.dart';
import 'package:ex_piliplus/pages/search_panel/video/desktop_preferences.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_setting_number.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_setting_surfaces.dart';
import 'package:ex_piliplus/pages/setting/models/recommend_settings.dart';
import 'package:ex_piliplus/pages/setting/models/style_settings.dart';
import 'package:ex_piliplus/pages/setting/slide_color_picker.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:ex_piliplus/utils/extension/get_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show ValueListenable, listEquals;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

Future<void> applyDesktopTextScale(double value, {bool reset = false}) async {
  if (reset) {
    await GStorage.setting.delete(SettingBoxKey.defaultTextScale);
  } else {
    await GStorage.setting.put(SettingBoxKey.defaultTextScale, value);
  }
  Get.appUpdate();
}

Future<void> applyDesktopUiScale(double value, {bool reset = false}) async {
  if (reset) {
    await GStorage.setting.delete(SettingBoxKey.uiScale);
  } else {
    await GStorage.setting.put(SettingBoxKey.uiScale, value);
  }
  ScaledWidgetsFlutterBinding.instance.scaleFactor = value;
  Get.appUpdate();
}

Future<void> applyDesktopDanmakuPreference(
  String key,
  double value, {
  bool reset = false,
}) async {
  if (reset) {
    await GStorage.setting.delete(key);
  } else {
    await GStorage.setting.put(key, value);
  }
  final player = PlPlayerController.instance;
  switch (key) {
    case SettingBoxKey.danmakuOpacity:
      if (player != null) player.danmakuOpacity.value = value;
    case SettingBoxKey.danmakuFontScale:
      DanmakuOptions.danmakuFontScale = value;
    case SettingBoxKey.danmakuShowArea:
      DanmakuOptions.danmakuShowArea = value;
    case SettingBoxKey.danmakuDuration:
      DanmakuOptions.danmakuDuration = value;
  }
  if (player != null && key != SettingBoxKey.danmakuOpacity) {
    player.danmakuController?.updateOption(
      DanmakuOptions.get(
        notFullscreen: !player.isFullScreen.value,
        speed: player.playbackSpeed,
      ),
    );
  }
}

Widget? desktopSettingPreference({
  required String id,
  required String title,
  required VoidCallback onChanged,
  required VoidCallback onRestart,
  VoidCallback? onOpenLegacy,
  ValueChanged<double?>? onPreview,
}) {
  return switch (id) {
    SettingBoxKey.themeMode => const SettingsThemeChoices(),
    SettingBoxKey.customColor => SettingsAccentChoices(onMore: onOpenLegacy),
    SettingBoxKey.defaultTextScale => DesktopSettingNumber(
      label: title,
      min: .85,
      max: 1.60,
      factor: 100,
      suffix: '%',
      divisions: 15,
      value: Pref.defaultTextScale,
      onChanged: applyDesktopTextScale,
      preview: _typeSample,
    ),
    SettingBoxKey.uiScale => DesktopSettingNumber(
      label: title,
      min: .5,
      max: 2,
      factor: 100,
      suffix: '%',
      divisions: 30,
      value: Pref.uiScale,
      onChanged: applyDesktopUiScale,
    ),
    SettingBoxKey.pageTransition => const _TransitionChoices(),
    SettingBoxKey.rcmdSource => _RecommendationSource(onChanged: onChanged),
    DesktopFeedLayout.preferenceKey => const _DensityChoices(search: false),
    DesktopSearchPreferences.densityKey => const _DensityChoices(search: true),
    SettingBoxKey.desktopSidebarShortcuts ||
    SettingBoxKey.navBarSort ||
    SettingBoxKey.tabBarSort => _NavigationEditor(
      storageKey: id,
      onSaved: id == SettingBoxKey.desktopSidebarShortcuts
          ? onChanged
          : onRestart,
    ),
    'playbackSpeed' || VideoBoxKey.playSpeedDefault => _DefaultSpeedChoices(
      onChanged: onChanged,
      onEdit: onOpenLegacy,
    ),
    SettingBoxKey.maxVolume => DesktopSettingNumber(
      label: title,
      min: 1,
      max: 3,
      factor: 100,
      suffix: '%',
      divisions: 40,
      value: Pref.maxVolume,
      onChanged: (value) async {
        await GStorage.setting.putAll({
          SettingBoxKey.maxVolume: value,
          if (Pref.desktopVolume > value) SettingBoxKey.desktopVolume: value,
        });
        onChanged();
      },
    ),
    SettingBoxKey.danmakuOpacity => _danmakuNumber(
      id,
      title,
      value: Pref.danmakuOpacity,
      min: 0,
      max: 1,
      divisions: 100,
      factor: 100,
      suffix: '%',
      onPreview: onPreview,
    ),
    SettingBoxKey.danmakuFontScale => _danmakuNumber(
      id,
      title,
      value: Pref.danmakuFontScale,
      min: .5,
      max: 2.5,
      divisions: 200,
      factor: 100,
      suffix: '%',
      onPreview: onPreview,
    ),
    SettingBoxKey.danmakuShowArea => _danmakuNumber(
      id,
      title,
      value: Pref.danmakuShowArea,
      min: .1,
      max: 1,
      divisions: 9,
      factor: 100,
      suffix: '%',
      onPreview: onPreview,
    ),
    SettingBoxKey.danmakuDuration => _danmakuNumber(
      id,
      title,
      value: Pref.danmakuDuration,
      min: 1,
      max: 50,
      divisions: 49,
      suffix: 's',
      onPreview: onPreview,
    ),
    _ => null,
  };
}

Widget _danmakuNumber(
  String id,
  String title, {
  required double value,
  required double min,
  required double max,
  required int divisions,
  required String suffix,
  double factor = 1,
  ValueChanged<double?>? onPreview,
}) => DesktopSettingNumber(
  label: title,
  value: value,
  min: min,
  max: max,
  divisions: divisions,
  suffix: suffix,
  factor: factor,
  onChanged: (value) => applyDesktopDanmakuPreference(id, value),
  onPreview: onPreview,
);

Widget _typeSample(BuildContext context, double scale) {
  final theme = Theme.of(context);
  final l10n = context.l10n;
  return _PreviewSurface(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Text(
            l10n.desktopSettingsPreviewVideo,
            textScaler: TextScaler.linear(scale),
            style: theme.textTheme.titleMedium,
          ),
          Text(
            l10n.desktopSettingsPreviewCreator,
            textScaler: TextScaler.linear(scale),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    ),
  );
}

class _PreviewSurface extends StatelessWidget {
  const _PreviewSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .72)),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class SettingsThemeChoices extends StatelessWidget {
  const SettingsThemeChoices({super.key});

  @override
  Widget build(BuildContext context) {
    final active = Pref.themeType;
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth / 3 - 6).clamp(78.0, 150.0);
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final type in ThemeType.values)
              Semantics(
                key: ValueKey('theme-choice-${type.name}'),
                selected: type == active,
                child: SizedBox(
                  width: width,
                  child: Material(
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                      side: BorderSide(
                        color: type == active
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outlineVariant,
                      ),
                    ),
                    color: type == active
                        ? theme.colorScheme.primaryContainer
                        : theme.colorScheme.surface,
                    child: InkWell(
                      mouseCursor: SystemMouseCursors.click,
                      onTap: type == active
                          ? null
                          : () => applySettingsThemeMode(type),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Column(
                          spacing: 6,
                          children: [
                            SizedBox(
                              height: 42,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(5),
                                child: Row(
                                  children: [
                                    if (type != .dark)
                                      Expanded(
                                        child: _ThemeSampleFrame(
                                          seed: theme.colorScheme.primary,
                                          brightness: Brightness.light,
                                        ),
                                      ),
                                    if (type != .light)
                                      Expanded(
                                        child: _ThemeSampleFrame(
                                          seed: theme.colorScheme.primary,
                                          brightness: Brightness.dark,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            Text(
                              type.localizedLabel(context.l10n),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: type == active
                                    ? theme.colorScheme.onPrimaryContainer
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ThemeSampleFrame extends StatelessWidget {
  const _ThemeSampleFrame({required this.seed, required this.brightness});

  final Color seed;
  final Brightness brightness;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );
    return ColoredBox(
      color: colors.surface,
      child: Row(
        children: [
          ColoredBox(
            color: colors.surfaceContainer,
            child: SizedBox(
              width: 13,
              child: Center(
                child: Icon(
                  Icons.home_outlined,
                  size: 7,
                  color: colors.primary,
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 4,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      height: 3,
                      width: 14,
                      color: colors.outlineVariant,
                    ),
                  ),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 3,
                      children: [
                        Expanded(
                          child: ColoredBox(color: colors.primaryContainer),
                        ),
                        Expanded(
                          child: ColoredBox(color: colors.secondaryContainer),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SettingsAccentChoices extends StatelessWidget {
  const SettingsAccentChoices({super.key, this.onMore, this.onCustom});
  final VoidCallback? onCustom;

  static Future<void> applyCustomColor(Color? value) async {
    if (value == null) return;
    await GStorage.setting.putAll({
      SettingBoxKey.dynamicColor: false,
      SettingBoxKey.customThemeColor: value.toARGB32(),
    });
    Get.updateMyAppTheme();
  }

  final VoidCallback? onMore;

  static const _colors = [0, 1, 2, 3, 4, 9, 11, 14];

  Future<void> _selectPreset(int index) async {
    await GStorage.setting.putAll({
      SettingBoxKey.dynamicColor: false,
      SettingBoxKey.customColor: index,
    });
    await GStorage.setting.delete(SettingBoxKey.customThemeColor);
    Get.updateMyAppTheme();
  }

  void _pick(BuildContext context) {
    showGlassDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.settingsCustomThemeColor),
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        clipBehavior: Clip.antiAlias,
        content: SlideColorPicker(
          color: Pref.customThemeColor ?? ColorScheme.of(context).primary,
          onChanged: applyCustomColor,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = ColorScheme.of(context);
    final selected = Pref.dynamicColor || Pref.customThemeColor != null
        ? -1
        : Pref.customColor;
    return Wrap(
      spacing: 6,
      runSpacing: 5,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final index in _colors)
          Semantics(
            selected: selected == index,
            child: IconButton(
              tooltip: colorThemeTypes[index].localizedLabel(l10n),
              visualDensity: VisualDensity.compact,
              onPressed: () => _selectPreset(index),
              icon: CircleAvatar(
                radius: 11,
                backgroundColor: colorThemeTypes[index].color,
                foregroundColor: Colors.black87,
                child: selected == index
                    ? const Icon(Icons.check_rounded, size: 15)
                    : null,
              ),
            ),
          ),
        IconButton.outlined(
          onPressed: onCustom ?? () => _pick(context),
          tooltip: l10n.settingsCustomThemeColor,
          visualDensity: VisualDensity.compact,
          icon: Icon(
            Icons.add_rounded,
            size: 18,
            color: Pref.customThemeColor ?? colors.onSurfaceVariant,
          ),
        ),
        if (onMore case final onMore?)
          IconButton(
            onPressed: onMore,
            tooltip: l10n.settingsAppTheme,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.more_horiz_rounded, size: 19),
          ),
      ],
    );
  }
}

class _RecommendationSource extends StatelessWidget {
  const _RecommendationSource({required this.onChanged});

  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => DesktopSettingChoice<RcmdSource>(
    items: [
      for (final type in RcmdSource.values)
        (type, type.localizedLabel(context.l10n)),
    ],
    value: Pref.rcmdSource,
    onSelected: (type) async {
      await applySettingsRecommendationSource(context, type);
      onChanged();
    },
  );
}

class _DensityChoices extends StatelessWidget {
  const _DensityChoices({required this.search});

  final bool search;

  @override
  Widget build(BuildContext context) {
    if (search) {
      final preferences = DesktopSearchPreferences.instance;
      return ValueListenableBuilder(
        valueListenable: preferences,
        builder: (context, value, _) => _buildChoices(
          context,
          value.density,
          preferences.selectDensity,
          isList: value.list,
          onChangeLayout: preferences.selectLayout,
        ),
      );
    }
    final layout = DesktopFeedLayout.instance;
    return ValueListenableBuilder(
      valueListenable: layout,
      builder: (context, _, _) =>
          _buildChoices(context, layout.density, layout.select),
    );
  }

  Widget _buildChoices(
    BuildContext context,
    DesktopFeedDensity density,
    ValueChanged<DesktopFeedDensity> onChanged, {
    bool isList = false,
    ValueChanged<bool>? onChangeLayout,
  }) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        if (onChangeLayout != null)
          ToggleButtons(
            isSelected: [!isList, isList],
            onPressed: (index) => onChangeLayout(index == 1),
            borderRadius: BorderRadius.circular(8),
            constraints: const BoxConstraints(minHeight: 32, minWidth: 36),
            children: [
              Tooltip(
                message: l10n.desktopSettingsGridLayout,
                child: const Icon(Icons.grid_view, size: 17),
              ),
              Tooltip(
                message: l10n.desktopSettingsListLayout,
                child: const Icon(Icons.view_list, size: 18),
              ),
            ],
          ),
        SettingsDensitySample(density: density, isList: isList),
        DesktopSettingChoice<DesktopFeedDensity>(
          items: [
            for (final value in DesktopFeedDensity.values)
              (value, value.label(context)),
          ],
          value: density,
          onSelected: onChanged,
        ),
      ],
    );
  }
}

class SettingsDensitySample extends StatelessWidget {
  const SettingsDensitySample({
    super.key,
    required this.density,
    required this.isList,
  });

  final DesktopFeedDensity density;
  final bool isList;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final count = 2 + density.index;
    return _PreviewSurface(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: DesktopContentMotion(
          revision: (density, isList),
          child: isList
              ? Column(
                  spacing: 8,
                  children: [
                    for (var index = 0; index < 2; index++)
                      Row(
                        spacing: 7,
                        children: [
                          _PreviewThumbnail(
                            tint: colors,
                            index: index,
                            width: 48,
                            height: 27,
                          ),
                          Expanded(
                            child: _CaptionLines(color: colors.outlineVariant),
                          ),
                        ],
                      ),
                  ],
                )
              : Row(
                  spacing: 7,
                  children: [
                    for (var index = 0; index < count; index++)
                      Expanded(
                        child: Column(
                          spacing: 5,
                          children: [
                            AspectRatio(
                              aspectRatio: 16 / 9,
                              child: _PreviewThumbnail(
                                tint: colors,
                                index: index,
                              ),
                            ),
                            _CaptionLines(color: colors.outlineVariant),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _PreviewThumbnail extends StatelessWidget {
  const _PreviewThumbnail({
    required this.tint,
    required this.index,
    this.width,
    this.height,
  });

  final ColorScheme tint;
  final int index;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final palette = [
      tint.secondaryContainer,
      tint.tertiaryContainer,
      tint.primaryContainer,
    ];
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: palette[index % palette.length],
        borderRadius: BorderRadius.circular(4),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.play_arrow_rounded,
        size: 16,
        color: tint.onSurfaceVariant,
      ),
    );
  }
}

class _CaptionLines extends StatelessWidget {
  const _CaptionLines({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 4,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FractionallySizedBox(
        widthFactor: .85,
        child: Container(height: 3, color: color),
      ),
      FractionallySizedBox(
        widthFactor: .56,
        child: Container(height: 3, color: color.withValues(alpha: .62)),
      ),
    ],
  );
}

class _TransitionChoices extends StatefulWidget {
  const _TransitionChoices();

  @override
  State<_TransitionChoices> createState() => _TransitionChoicesState();
}

class _TransitionChoicesState extends State<_TransitionChoices>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(value: 1, vsync: this);
  late final _sampleRoute = _TransitionSampleRoute();

  void _play() {
    if (DesktopMotion.reduced(context)) {
      _progress.value = 1;
    } else {
      _progress
        ..duration = switch (Get.defaultTransition) {
          Transition.zoom => DesktopMotion.page,
          Transition.fadeIn => DesktopMotion.enter,
          _ => const Duration(milliseconds: 300),
        }
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    _sampleRoute.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Row(
          spacing: 6,
          children: [
            Flexible(
              child: DropdownButton<Transition>(
                isExpanded: true,
                value: Pref.pageTransition,
                items: [
                  for (final transition in Transition.values)
                    DropdownMenuItem(
                      value: transition,
                      child: Text(
                        transition == .native
                            ? l10n.commonDefault
                            : transition.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (transition) async {
                  if (transition == null) return;
                  await applySettingsPageTransition(context, transition);
                  if (!mounted) return;
                  setState(() {});
                  _play();
                },
              ),
            ),
            IconButton(
              tooltip: l10n.commonPreview,
              onPressed: DesktopMotion.reduced(context) ? null : _play,
              icon: const Icon(Icons.play_arrow_rounded, size: 20),
            ),
          ],
        ),
        _PreviewSurface(
          child: SizedBox(
            height: 72,
            child: LayoutBuilder(
              builder: (context, constraints) => Stack(
                fit: StackFit.expand,
                alignment: Alignment.center,
                children: [
                  Center(
                    child: Container(
                      width: math.min(constraints.maxWidth * .65, 220),
                      height: 48,
                      decoration: BoxDecoration(
                        color: colors.surfaceContainer,
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                  ),
                  if (DesktopMotion.reduced(context))
                    _SampleSettingsPage(colors: colors)
                  else
                    _sampleRoute.buildTransitions(
                      context,
                      _progress,
                      kAlwaysDismissedAnimation,
                      _SampleSettingsPage(colors: colors),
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

class _SampleSettingsPage extends StatelessWidget {
  const _SampleSettingsPage({required this.colors});

  final ColorScheme colors;

  @override
  Widget build(BuildContext context) => Center(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: const SizedBox(
        width: 70,
        height: 43,
        child: Icon(Icons.wysiwyg_outlined, size: 20),
      ),
    ),
  );
}

class _TransitionSampleRoute extends GetPageRoute<void> {
  @override
  bool get popGestureInProgress => false;

  @override
  bool get popGestureEnabled => false;
}

class _DefaultSpeedChoices extends StatelessWidget {
  const _DefaultSpeedChoices({required this.onChanged, this.onEdit});

  final VoidCallback onChanged;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final current = Pref.playSpeedDefault;
    final speeds = <double>{...Pref.speedList, current}.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 7,
      children: [
        DesktopSettingChoice<double>(
          value: current,
          items: [for (final speed in speeds) (speed, '$speed×')],
          onSelected: (speed) async {
            await GStorage.video.put(VideoBoxKey.playSpeedDefault, speed);
            onChanged();
          },
        ),
        if (onEdit case final onEdit?)
          TextButton(
            onPressed: onEdit,
            child: Text(context.l10n.settingsPlaybackSpeedList),
          ),
      ],
    );
  }
}

class _NavigationEditor extends StatefulWidget {
  const _NavigationEditor({required this.storageKey, required this.onSaved});

  final String storageKey;
  final VoidCallback onSaved;

  @override
  State<_NavigationEditor> createState() => _NavigationEditorState();
}

class _NavigationEditorState extends State<_NavigationEditor> {
  late List<int> _saved;
  late List<int> _order;
  bool get _isShortcut =>
      widget.storageKey == SettingBoxKey.desktopSidebarShortcuts;
  bool get _isSidebar => widget.storageKey == SettingBoxKey.navBarSort;
  Iterable<Enum> get _available => _isShortcut
      ? DesktopSidebarShortcut.values
      : _isSidebar
      ? NavigationBarType.desktopValues
      : HomeTabType.values;

  @override
  void initState() {
    super.initState();
    _read();
  }

  List<int> _current() {
    if (_isShortcut) {
      return Pref.desktopSidebarShortcuts.map((item) => item.index).toList();
    }
    if (_isSidebar) {
      return Pref.navigationBars.map((item) => item.index).toList();
    }
    final raw = GStorage.setting.get(widget.storageKey);
    if (raw is! Iterable) return _available.map((item) => item.index).toList();
    final availableIds = _available.map((item) => item.index).toSet();
    final active = raw.whereType<int>().where(availableIds.contains).toSet();
    return active.isEmpty ? availableIds.toList() : active.toList();
  }

  void _read() {
    _saved = _current();
    _order = {..._saved, ..._available.map((item) => item.index)}.toList();
  }

  @override
  void didUpdateWidget(_NavigationEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.storageKey != widget.storageKey ||
        !listEquals(_saved, _current())) {
      _read();
    }
  }

  Future<void> _save() async {
    await GStorage.setting.put(widget.storageKey, _saved.toList());
    if (mounted) widget.onSaved();
  }

  Widget _option(BuildContext context, int id, int position) {
    final l10n = context.l10n;
    final colors = ColorScheme.of(context);
    final active = _saved.contains(id);
    final title = _isShortcut
        ? DesktopSidebarShortcut.values[id].localizedLabel(l10n)
        : _isSidebar
        ? NavigationBarType.values[id].localizedLabel(l10n)
        : HomeTabType.values[id].localizedLabel(l10n);
    return ListTile(
      key: ValueKey(id),
      visualDensity: VisualDensity.compact,
      minTileHeight: 40,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      minLeadingWidth: 18,
      leading: ReorderableDragStartListener(
        index: position,
        child: Tooltip(
          message: l10n.settingsLongPressToReorder,
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: Icon(Icons.drag_indicator, size: 18, color: colors.outline),
          ),
        ),
      ),
      title: Text(title, style: Theme.of(context).textTheme.bodySmall),
      trailing: Switch(
        value: active,
        onChanged: !_isShortcut && _saved.length == 1 && active
            ? null
            : (enabled) {
                setState(() {
                  final active = _saved.toSet();
                  if (enabled) {
                    active.add(id);
                  } else {
                    active.remove(id);
                  }
                  _saved = _order.where(active.contains).toList();
                });
                _save();
              },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _PreviewSurface(
    child: ReorderableListView(
      primary: false,
      shrinkWrap: true,
      buildDefaultDragHandles: false,
      physics: const NeverScrollableScrollPhysics(),
      onReorderItem: (old, next) {
        setState(() {
          _order.insert(next, _order.removeAt(old));
          final active = _saved.toSet();
          _saved = _order.where(active.contains).toList();
        });
        _save();
      },
      children: [
        for (var index = 0; index < _order.length; index++)
          _option(context, _order[index], index),
      ],
    ),
  );
}

typedef DesktopSettingAdjustment = ({String id, double value});

class DesktopDanmakuSettingsPreview extends StatelessWidget {
  const DesktopDanmakuSettingsPreview({super.key, required this.adjustment});

  final ValueListenable<DesktopSettingAdjustment?> adjustment;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: adjustment,
      builder: (context, pending, _) {
        double value(String key, double fallback) =>
            pending?.id == key ? pending!.value : fallback;
        return _DanmakuSample(
          opacity: value(SettingBoxKey.danmakuOpacity, Pref.danmakuOpacity),
          fontScale: value(
            SettingBoxKey.danmakuFontScale,
            Pref.danmakuFontScale,
          ),
          area: value(SettingBoxKey.danmakuShowArea, Pref.danmakuShowArea),
          duration: value(SettingBoxKey.danmakuDuration, Pref.danmakuDuration),
          enabled: Pref.enableShowDanmaku,
        );
      },
    );
  }
}

class _DanmakuSample extends StatefulWidget {
  const _DanmakuSample({
    required this.opacity,
    required this.fontScale,
    required this.area,
    required this.duration,
    required this.enabled,
  });

  final double opacity;
  final double fontScale;
  final double area;
  final double duration;
  final bool enabled;

  @override
  State<_DanmakuSample> createState() => _DanmakuSampleState();
}

class _DanmakuSampleState extends State<_DanmakuSample>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(vsync: this);

  void _play() {
    if (!widget.enabled || DesktopMotion.reduced(context)) {
      _progress
        ..stop()
        ..value = .3;
    } else {
      _progress
        ..duration = Duration(milliseconds: (widget.duration * 1000).round())
        ..forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _play();
  }

  @override
  void didUpdateWidget(_DanmakuSample oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration ||
        oldWidget.enabled != widget.enabled ||
        _progress.isCompleted &&
            (oldWidget.area != widget.area ||
                oldWidget.fontScale != widget.fontScale ||
                oldWidget.opacity != widget.opacity)) {
      _play();
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    const height = 108.0;
    return _PreviewSurface(
      child: SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final areaHeight = height * widget.area.clamp(0, 1);
            return Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Color(0xFF20232B)),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: areaHeight,
                  child: ClipRect(
                    child: ColoredBox(
                      color: Colors.white.withValues(alpha: .05),
                      child: !widget.enabled
                          ? const SizedBox.expand()
                          : AnimatedBuilder(
                              animation: _progress,
                              builder: (context, _) => Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  for (var line = 0; line < 3; line++)
                                    Positioned(
                                      left:
                                          width *
                                          ((.13 +
                                                  line * .29 -
                                                  _progress.value) %
                                              1),
                                      top: 7 + line * 23,
                                      child: Text(
                                        switch (line) {
                                          0 => l10n.playerDanmakuScrolling,
                                          1 => l10n.commonPreview,
                                          _ => l10n.playerDanmakuColored,
                                        },
                                        maxLines: 1,
                                        textScaler: TextScaler.noScaling,
                                        style: TextStyle(
                                          fontSize: 12 * widget.fontScale,
                                          color:
                                              (line == 2
                                                      ? Colors.amberAccent
                                                      : Colors.white)
                                                  .withValues(
                                                    alpha: widget.opacity.clamp(
                                                      0,
                                                      1,
                                                    ),
                                                  ),
                                          shadows: const [
                                            Shadow(
                                              blurRadius: 3,
                                              color: Colors.black,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                    ),
                  ),
                ),
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: IconButton(
                    tooltip: l10n.commonPreview,
                    onPressed: widget.enabled ? _play : null,
                    color: Colors.white,
                    icon: const Icon(Icons.replay_rounded, size: 18),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class DesktopPlaybackSettingsPreview extends StatelessWidget {
  const DesktopPlaybackSettingsPreview({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return StreamBuilder(
      stream: GStorage.video.watch(key: VideoBoxKey.playSpeedDefault),
      builder: (context, _) {
        return _PreviewSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ColoredBox(
                color: Colors.black87,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  child: Column(
                    spacing: 6,
                    children: [
                      const SizedBox(
                        height: 56,
                        child: Icon(
                          Icons.movie_outlined,
                          color: Colors.white54,
                        ),
                      ),
                      LinearProgressIndicator(
                        value: .35,
                        minHeight: 2,
                        color: colors.primary,
                        backgroundColor: Colors.white24,
                      ),
                      DefaultTextStyle(
                        style: Theme.of(context).textTheme.labelSmall!
                            .copyWith(color: Colors.white70),
                        child: Row(
                          spacing: 8,
                          children: [
                            const Icon(
                              Icons.play_arrow,
                              color: Colors.white,
                              size: 17,
                            ),
                            const Icon(
                              Icons.volume_up_outlined,
                              color: Colors.white70,
                              size: 16,
                            ),
                            const Text('01:32 / 04:26'),
                            const Spacer(),
                            Text('${Pref.playSpeedDefault}×'),
                            const Icon(
                              Icons.fullscreen,
                              color: Colors.white70,
                              size: 16,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (Pref.showDesktopDanmakuBar)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  child: Row(
                    spacing: 8,
                    children: [
                      const Icon(Icons.subtitles_outlined, size: 17),
                      Expanded(
                        child: Text(
                          context.l10n.playerDanmakuInputHint,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
