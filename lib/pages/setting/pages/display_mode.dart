import 'package:ex_piliplus/pages/setting/pages/mobile_tools.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';

import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:hive_ce/hive.dart';

class SetDisplayMode extends StatefulWidget {
  const SetDisplayMode({super.key});

  @override
  State<SetDisplayMode> createState() => _SetDisplayModeState();
}

class _SetDisplayModeState extends State<SetDisplayMode> {
  List<DisplayMode> modes = <DisplayMode>[];
  DisplayMode? active;
  DisplayMode? preferred;

  Box setting = GStorage.setting;

  @override
  void initState() {
    super.initState();
    init();
  }

  // 获取所有的mode
  Future<void> fetchAll() async {
    preferred = await FlutterDisplayMode.preferred;
    active = await FlutterDisplayMode.active;
    setting.put(SettingBoxKey.displayMode, preferred.toString());
    if (mounted) {
      setState(() {});
    }
  }

  // 初始化mode/手动设置
  Future<void> init() async {
    try {
      modes = await FlutterDisplayMode.supported;
    } on PlatformException catch (e) {
      if (kDebugMode) debugPrint(e.toString());
    }

    final value = setting.get(SettingBoxKey.displayMode);
    if (value != null) {
      preferred = modes.firstWhereOrNull((e) => e.toString() == value);
    }

    preferred ??= DisplayMode.auto;

    FlutterDisplayMode.setPreferredMode(preferred!).whenComplete(() {
      Timer(const Duration(milliseconds: 100), fetchAll);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: toolAppBar(
        title: Text(context.l10n.settingsScreenRefreshRateTitle),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding:
                MediaQuery.viewPaddingOf(context).copyWith(top: 0, bottom: 0) +
                const EdgeInsets.only(left: 25, top: 10, bottom: 5),
            child: Text(
              context.l10n.settingsRestartIfDisplayModeFails,
              style: TextStyle(color: Theme.of(context).colorScheme.outline),
            ),
          ),
          Expanded(
            child: RadioGroup(
              onChanged: (newMode) {
                FlutterDisplayMode.setPreferredMode(newMode!).whenComplete(
                  () => Timer(const Duration(milliseconds: 100), fetchAll),
                );
              },
              groupValue: preferred,
              child: ListView.builder(
                itemCount: modes.length,
                itemBuilder: (context, index) {
                  final DisplayMode mode = modes[index];
                  final isAuto = mode == DisplayMode.auto;
                  final selected = mode == preferred;
                  final c = ColorScheme.of(context);
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 5,
                    ),
                    child: Material(
                      color: selected ? c.primaryContainer : c.surfaceContainer,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: RadioListTile<DisplayMode>(
                        value: mode,
                        secondary: Icon(
                          isAuto
                              ? Icons.auto_mode_rounded
                              : Icons.smartphone_rounded,
                        ),
                        title: Text(
                          isAuto
                              ? context.l10n.settingsAutomatic
                              : '${mode.refreshRate.toStringAsFixed(mode.refreshRate % 1 == 0 ? 0 : 2)} Hz',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: isAuto
                            ? null
                            : Text(
                                '${mode.width} × ${mode.height}${mode == active ? '  ${context.l10n.settingsSystemModeMarker}' : ''}',
                              ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
