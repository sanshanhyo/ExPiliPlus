import 'dart:async';

import 'package:ex_piliplus/common/widgets/glass_surface.dart';

import 'package:ex_piliplus/pages/setting/desktop/settings_restart_notice.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/flutter/list_tile.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart' hide ListTile;
import 'package:hive_ce/hive.dart';

class SetSwitchItem extends StatefulWidget {
  final String title;
  final String? subtitle;
  final String setKey;
  final bool defaultVal;
  final ValueChanged<bool>? onChanged;
  final bool needReboot;
  final Widget? leading;
  final void Function(BuildContext context)? onTap;
  final bool enabled;
  final Future<bool> Function()? onDisabledTap;
  final EdgeInsetsGeometry? contentPadding;
  final TextStyle? titleStyle;
  final bool isSplit;

  const SetSwitchItem({
    super.key,
    required this.title,
    this.subtitle,
    required this.setKey,
    this.defaultVal = false,
    this.onChanged,
    this.needReboot = false,
    this.leading,
    this.onTap,
    this.enabled = true,
    this.onDisabledTap,
    this.contentPadding,
    this.titleStyle,
    this.isSplit = false,
  });

  @override
  State<SetSwitchItem> createState() => _SetSwitchItemState();
}

class _SetSwitchItemState extends State<SetSwitchItem> {
  late bool val;
  StreamSubscription<BoxEvent>? _settingSubscription;

  void _watchSetting() {
    final changes = GStorage.setting.watch(key: widget.setKey);
    _settingSubscription = changes.listen((_) {
      if (mounted) {
        setState(_setVal);
      }
    });
  }

  void _setVal() {
    val = GStorage.setting.get(widget.setKey, defaultValue: widget.defaultVal);
  }

  @override
  void didUpdateWidget(SetSwitchItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.setKey != widget.setKey) {
      _settingSubscription?.cancel();
      _watchSetting();
    }
    if (oldWidget.setKey != widget.setKey ||
        oldWidget.defaultVal != widget.defaultVal ||
        PlatformUtils.isDesktop) {
      _setVal();
    }
  }

  @override
  void initState() {
    super.initState();
    _setVal();
    _watchSetting();
  }

  @override
  void dispose() {
    _settingSubscription?.cancel();
    super.dispose();
  }

  Future<void> switchChange([bool? value]) async {
    val = value ?? !val;

    if (val && widget.setKey == SettingBoxKey.badCertificateCallback) {
      val = await showConfirmDialog(
        context: context,
        title: Text(context.l10n.settingsDisableSslVerification),
        content: Text(context.l10n.settingsDisableSslVerificationDescription),
      );
      if (!val) return;
    }

    final changedValue = val;
    await GStorage.setting.put(widget.setKey, changedValue);

    widget.onChanged?.call(changedValue);
    if (mounted && widget.needReboot) {
      showSettingsRestartNotice(context);
    }
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> disabledTap() async {
    final enabled = await widget.onDisabledTap?.call() ?? false;
    if (!mounted || !enabled) return;
    await switchChange(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleStyle =
        widget.titleStyle ??
        theme.textTheme.titleMedium!.copyWith(
          color: !widget.enabled || widget.onTap != null && !val
              ? theme.colorScheme.outline
              : null,
        );
    final subTitleStyle = theme.textTheme.labelMedium!.copyWith(
      color: theme.colorScheme.outline,
    );
    final leading = widget.enabled || widget.leading == null
        ? widget.leading
        : IconTheme.merge(
            data: IconThemeData(color: theme.colorScheme.outline),
            child: widget.leading!,
          );

    final switchBtn = Transform.scale(
      scale: 0.8,
      alignment: .centerRight,
      child: GlassSwitchShell(
        child: Switch(
          value: val,
          onChanged: widget.enabled
              ? switchChange
              : (_) {
                  disabledTap();
                },
          thumbColor: widget.enabled
              ? null
              : WidgetStatePropertyAll(theme.colorScheme.outline),
          trackColor: widget.enabled
              ? null
              : WidgetStatePropertyAll(theme.colorScheme.outlineVariant),
        ),
      ),
    );

    Widget child(Widget? trailing) => ListTile(
      contentPadding: widget.contentPadding,
      enabled: widget.enabled || widget.onDisabledTap != null,
      onTap: !widget.enabled && widget.onDisabledTap != null
          ? disabledTap
          : widget.onTap == null
          ? switchChange
          : () => widget.onTap!(context),
      title: Text(widget.title, style: titleStyle),
      subtitle: widget.subtitle != null
          ? Text(
              widget.subtitle!,
              style: !widget.enabled
                  ? subTitleStyle.copyWith(color: theme.colorScheme.outline)
                  : subTitleStyle,
            )
          : null,
      leading: leading,
      trailing: trailing,
    );

    if (widget.isSplit) {
      return Row(
        children: [
          Expanded(child: child(null)),
          SizedBox(
            height: 25,
            child: VerticalDivider(
              width: 1,
              color: theme.colorScheme.outline.withValues(alpha: .3),
            ),
          ),
          Padding(
            padding: const .only(left: 4, right: 24),
            child: switchBtn,
          ),
        ],
      );
    }

    return child(switchBtn);
  }
}
