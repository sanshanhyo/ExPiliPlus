import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/pages/setting/slide_color_picker.dart';
import 'package:ex_piliplus/pages/setting/pages/mobile_tools.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';

import 'dart:io' show Platform;

import 'package:ex_piliplus/common/skeleton/video_card_h.dart';
import 'package:ex_piliplus/common/skeleton/video_card_v.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/animated_height.dart';
import 'package:ex_piliplus/common/widgets/color_palette.dart';
import 'package:ex_piliplus/services/app_theme.dart';
import 'package:ex_piliplus/models/common/home_tab_type.dart';
import 'package:ex_piliplus/models/common/nav_bar_config.dart';
import 'package:ex_piliplus/models/common/theme/theme_color_type.dart';
import 'package:ex_piliplus/models/common/theme/theme_type.dart';
import 'package:ex_piliplus/pages/mine/controller.dart';
import 'package:ex_piliplus/pages/setting/widgets/popup_item.dart';
import 'package:ex_piliplus/pages/setting/widgets/select_dialog.dart';
import 'package:ex_piliplus/utils/extension/get_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/theme_utils.dart';

import 'package:collection/collection.dart';
import 'package:flex_seed_scheme/flex_seed_scheme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class ColorSelectPage extends StatefulWidget {
  const ColorSelectPage({super.key});

  @override
  State<ColorSelectPage> createState() => _ColorSelectPageState();
}

class Item {
  Item({
    required this.expandedValue,
    required this.headerValue,
    this.isExpanded = false,
  });

  String expandedValue;
  String headerValue;
  bool isExpanded;
}

class _ColorSelectPageState extends State<ColorSelectPage> {
  final ctr = Get.put(_ColorSelectController());
  FlexSchemeVariant _dynamicSchemeVariant = Pref.schemeVariant;

  Future<void> _onChanged([bool? val]) async {
    val ??= !ctr.dynamicColor.value;
    if (val && !await AppTheme.loadPlatformColors()) {
      if (!mounted) return;
      SmartDialog.showToast(context.l10n.settingsDynamicColorUnsupported);
      return;
    }
    ctr.dynamicColor.value = val;
    await GStorage.setting.put(SettingBoxKey.dynamicColor, val);
    Get.updateMyAppTheme();
  }

  Future<void> _custom() async {
    final current = Pref.customThemeColor;
    await showGlassDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        clipBehavior: Clip.antiAlias,
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        title: Text(ctx.l10n.settingsCustomThemeColor),
        content: SlideColorPicker(
          color: current ?? colorThemeTypes[ctr.currentColor.value].color,
          showResetBtn: current != null,
          onChanged: (color) async {
            if (color == null) {
              await GStorage.setting.delete(SettingBoxKey.customThemeColor);
            } else {
              await GStorage.setting.putAll({
                SettingBoxKey.customThemeColor: color.toARGB32(),
                SettingBoxKey.dynamicColor: false,
              });
              ctr.dynamicColor.value = false;
            }
            if (mounted) setState(() {});
            Get.updateMyAppTheme();
          },
        ),
      ),
    );
  }

  Future<void> _resetColors() async {
    await GStorage.setting.deleteAll([
      SettingBoxKey.customColor,
      SettingBoxKey.customThemeColor,
      SettingBoxKey.schemeVariant,
      SettingBoxKey.dynamicColor,
    ]);
    if (!Platform.isIOS) await AppTheme.loadPlatformColors();
    if (!mounted) return;
    ctr.currentColor.value = Pref.customColor;
    ctr.dynamicColor.value = Pref.dynamicColor;
    setState(() => _dynamicSchemeVariant = Pref.schemeVariant);
    Get.updateMyAppTheme();
  }

  late ThemeData theme;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    theme = Theme.of(context);
  }

  @override
  Widget build(BuildContext context) {
    final titleStyle = theme.textTheme.titleMedium!;
    final subTitleStyle = theme.textTheme.labelMedium!.copyWith(
      color: theme.colorScheme.outline,
    );
    final padding = MediaQuery.viewPaddingOf(
      context,
    ).copyWith(top: 0, bottom: 0);
    final controls = <Widget>[
      ListTile(
        onTap: () async {
          final result = await showGlassDialog<ThemeType>(
            context: context,
            builder: (context) => SelectDialog<ThemeType>(
              title: context.l10n.settingsThemeMode,
              value: ctr.themeType.value,
              values: ThemeType.values
                  .map((e) => (e, e.localizedLabel(context.l10n)))
                  .toList(),
            ),
          );
          if (result != null) {
            try {
              Get.find<MineController>().themeType.value = result;
            } catch (_) {}
            ctr.themeType.value = result;
            GStorage.setting.put(SettingBoxKey.themeMode, result.index);
            Get.changeThemeMode(ThemeUtils.themeMode = result.toThemeMode);
          }
        },
        leading: const Icon(Icons.flashlight_on_outlined),
        title: Text(context.l10n.settingsThemeMode, style: titleStyle),
        subtitle: Obx(
          () => Text(
            context.l10n.settingsCurrentMode(
              ctr.themeType.value.localizedLabel(context.l10n),
            ),
            style: subTitleStyle,
          ),
        ),
      ),
      Obx(
        () => PopupListTile<FlexSchemeVariant>(
          enabled: !ctr.dynamicColor.value,
          leading: const Icon(Icons.palette_outlined),
          title: Text(context.l10n.settingsPaletteStyle),
          value: () =>
              (_dynamicSchemeVariant, _dynamicSchemeVariant.variantName),
          itemBuilder: (_) => FlexSchemeVariant.values
              .map(
                (e) => PopupMenuItem(value: e, child: Text(e.variantName)),
              )
              .toList(),
          onSelected: (value, setState) {
            this.setState(() => _dynamicSchemeVariant = value);
            GStorage.setting
                .put(SettingBoxKey.schemeVariant, value.index)
                .whenComplete(Get.updateMyAppTheme);
          },
        ),
      ),
      if (!Platform.isIOS)
        Obx(
          () => ListTile(
            title: Text(context.l10n.settingsDynamicColor),
            trailing: PlatformUtils.isMobile
                ? GlassSwitchShell(
                    child: Switch(
                      value: ctr.dynamicColor.value,
                      onChanged: _onChanged,
                    ),
                  )
                : null,
            leading: PlatformUtils.isMobile
                ? const Icon(Icons.auto_awesome_outlined)
                : ExcludeFocus(
                    child: Checkbox(
                      value: ctr.dynamicColor.value,
                      onChanged: _onChanged,
                      materialTapTargetSize: .shrinkWrap,
                      visualDensity: const .new(horizontal: -4, vertical: -4),
                    ),
                  ),
            onTap: _onChanged,
          ),
        ),
    ];
    final palettes = <Widget>[
      Padding(
        padding: PlatformUtils.isMobile
            ? const EdgeInsets.symmetric(vertical: 16)
            : padding + const .all(12),
        child: Obx(
          () => AnimatedHeight(
            expand: !ctr.dynamicColor.value,
            duration: const Duration(milliseconds: 200),
            child: Wrap(
              alignment: .center,
              spacing: PlatformUtils.isMobile ? 12 : 22,
              runSpacing: PlatformUtils.isMobile ? 12 : 18,
              children: colorThemeTypes.mapIndexed(
                (i, e) {
                  Future<void> select() async {
                    ctr.currentColor.value = i;
                    await Future.wait([
                      GStorage.setting.put(SettingBoxKey.customColor, i),
                      GStorage.setting.delete(
                        SettingBoxKey.customThemeColor,
                      ),
                    ]);
                    if (mounted) setState(() {});
                    Get.updateMyAppTheme();
                  }

                  if (PlatformUtils.isMobile) {
                    final selected =
                        Pref.customThemeColor == null &&
                        ctr.currentColor.value == i;
                    final color = e.color.asColorSchemeSeed(
                      _dynamicSchemeVariant,
                      theme.brightness,
                    );
                    final label = e.localizedLabel(context.l10n);
                    return Semantics(
                      button: true,
                      selected: selected,
                      label: label,
                      child: Tooltip(
                        message: label,
                        excludeFromSemantics: true,
                        child: InkWell(
                          onTap: select,
                          customBorder: const CircleBorder(),
                          child: AnimatedContainer(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 160),
                            width: 48,
                            height: 48,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: selected
                                    ? theme.colorScheme.primary
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                            child: ColorPalette(
                              colorScheme: color,
                              selected: selected,
                              showBgColor: false,
                            ),
                          ),
                        ),
                      ),
                    );
                  }
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: select,
                    child: Column(
                      spacing: 3,
                      children: [
                        ColorPalette(
                          colorScheme: e.color.asColorSchemeSeed(
                            _dynamicSchemeVariant,
                            theme.brightness,
                          ),
                          selected:
                              Pref.customThemeColor == null &&
                              ctr.currentColor.value == i,
                        ),
                        Text(
                          e.localizedLabel(context.l10n),
                          style: TextStyle(
                            fontSize: 12,
                            color: ctr.currentColor.value != i
                                ? theme.colorScheme.outline
                                : null,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ).toList(),
            ),
          ),
        ),
      ),
    ];
    if (PlatformUtils.isMobile) {
      final l = context.l10n;
      final custom = Pref.customThemeColor;
      return Scaffold(
        appBar: toolAppBar(
          title: Text(l.settingsAppTheme),
          actions: [
            IconButton(
              tooltip: l.settingsReset,
              onPressed: _resetColors,
              icon: const Icon(Icons.restart_alt_rounded),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const ThemeControlPreview(),
              const SizedBox(height: 18),
              ToolGroup(children: controls),
              const SizedBox(height: 18),
              ToolGroup(
                children: [
                  ...palettes,
                  ListTile(
                    onTap: _custom,
                    leading: Icon(
                      Icons.colorize_rounded,
                      color: custom ?? theme.colorScheme.primary,
                    ),
                    title: Text(l.settingsCustomThemeColor),
                    trailing: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(title: Text(context.l10n.settingsChooseAppTheme)),
      body: ListView(
        children: [
          ...controls,
          ...palettes,
          Padding(padding: padding, child: const _Preview()),
        ],
      ),
    );
  }
}

class _ColorSelectController extends GetxController {
  final RxBool dynamicColor = Pref.dynamicColor.obs;
  final RxInt currentColor = Pref.customColor.obs;
  final Rx<ThemeType> themeType = Pref.themeType.obs;
}

class _Preview extends StatelessWidget {
  const _Preview();

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    const cardH = SizedBox(
      height: 110,
      child: VideoCardHSkeleton(skeleton: false),
    );
    const cardV = Expanded(
      child: SizedBox(
        height: 200,
        child: Card(child: VideoCardVSkeleton(skeleton: false)),
      ),
    );
    final child = Column(
      crossAxisAlignment: .start,
      children: [
        Padding(
          padding: const .fromLTRB(14, 8, 14, 0),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: const .all(.circular(25)),
                      color: colorScheme.onSecondaryContainer.withValues(
                        alpha: 0.05,
                      ),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 14),
                        Icon(
                          Icons.search_outlined,
                          color: colorScheme.onSecondaryContainer,
                        ),
                        const SizedBox(width: 10),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                onPressed: () {},
                icon: const Icon(Icons.notifications_none),
              ),
              const SizedBox(width: 8),
              IconButton(
                style: IconButton.styleFrom(
                  padding: .zero,
                  backgroundColor: colorScheme.onInverseSurface,
                ),
                onPressed: () {},
                icon: Icon(
                  Icons.person_rounded,
                  size: 22,
                  color: colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
        DefaultTabController(
          initialIndex: 1,
          length: HomeTabType.values.length,
          child: SizedBox(
            height: 42,
            child: TabBar(
              dividerHeight: 0,
              tabs: HomeTabType.values.map((e) => Tab(text: e.label)).toList(),
            ),
          ),
        ),
        const Padding(
          padding: .symmetric(horizontal: Style.safeSpace, vertical: 5),
          child: Row(
            spacing: 8,
            children: [cardV, cardV],
          ),
        ),
        cardH,
        cardH,
        const SizedBox(height: 5),
        NavigationBar(
          destinations: NavigationBarType.values
              .map(
                (item) => NavigationDestination(
                  icon: item.icon,
                  label: item.label,
                ),
              )
              .toList(),
        ),
      ],
    );

    return ExcludeFocus(
      child: IgnorePointer(
        child: Center(
          child: ConstrainedBox(
            constraints: const .new(maxWidth: 380),
            child: child,
          ),
        ),
      ),
    );
  }
}
