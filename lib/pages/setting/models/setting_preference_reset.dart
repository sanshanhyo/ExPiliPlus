import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter/widgets.dart';

/// Restores one known preference through the same live update as its editor.
@immutable
class SettingPreferenceReset {
  const SettingPreferenceReset({
    required this.isModified,
    required this.restore,
    this.requiresRestart = false,
  });

  final bool Function() isModified;
  final Future<void> Function(BuildContext context) restore;
  final bool requiresRestart;

  /// Only use for keys with an existing default in Pref or the feature.
  /// Account records, rules and other user data must use their own editors.
  factory SettingPreferenceReset.preferences({
    required List<String> keys,
    bool Function()? isModified,
    Future<void> Function(BuildContext context)? onRestored,
    bool requiresRestart = false,
  }) => SettingPreferenceReset(
    isModified:
        isModified ??
        () => keys.any((key) => GStorage.setting.containsKey(key)),
    restore: (context) async {
      await GStorage.setting.deleteAll(keys);
      if (context.mounted) await onRestored?.call(context);
    },
    requiresRestart: requiresRestart,
  );
}
