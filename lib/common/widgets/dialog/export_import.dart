import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'dart:async' show FutureOr;
import 'dart:convert' show utf8, jsonDecode;
import 'dart:io';
import 'dart:typed_data' show Uint8List;

import 'package:ex_piliplus/common/constants.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/scale_app.dart';
import 'package:ex_piliplus/pages/rcmd/widgets/desktop_feed_layout.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/services/app_font_manager.dart';
import 'package:ex_piliplus/services/app_locale_controller.dart';
import 'package:ex_piliplus/utils/extension/get_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/theme_utils.dart';
import 'package:ex_piliplus/common/widgets/dialog/simple_dialog_option.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/config_archive.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/file_ext.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/storage_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show Clipboard;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_navigation/src/extension_navigation.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/re_highlight.dart';
import 'package:re_highlight/styles/base16/github.dart';
import 'package:re_highlight/styles/github-dark.dart';

void exportToClipBoard({
  required ValueGetter<String> onExport,
}) {
  Utils.copyText(onExport());
}

void exportToLocalFile({
  required ValueGetter<String> onExport,
  required ValueGetter<String> localFileName,
}) {
  final res = utf8.encode(onExport());
  StorageUtils.saveBytes2File(
    name:
        '${Constants.appName}_${localFileName()}_'
        '${DateFormat('yyyyMMddHHmmss').format(DateTime.now())}.json',
    bytes: res,
  );
}

Future<void> importFromClipBoard<T>(
  BuildContext context, {
  required String title,
  required ValueGetter<String> onExport,
  required FutureOr<void> Function(T json) onImport,
  bool showConfirmDialog = true,
}) async {
  final l10n = context.l10n;
  final data = await Clipboard.getData('text/plain');
  if (data?.text case final text? when (text.isNotEmpty)) {
    if (!context.mounted) return;
    final T json;
    final String formatText;
    try {
      json = jsonDecode(text);
      formatText = Utils.jsonEncoder.convert(json);
    } catch (e) {
      SmartDialog.showToast(l10n.importJsonParseFailed('$e'));
      return;
    }
    bool? executeImport;
    if (showConfirmDialog) {
      final highlight = Highlight()..registerLanguage('json', langJson);
      final result = highlight.highlight(
        code: formatText,
        language: 'json',
      );
      late TextSpanRenderer renderer;
      bool? isDarkMode;
      executeImport = await showGlassDialog<bool>(
        context: context,
        builder: (context) {
          final colorScheme = ColorScheme.of(context);
          final isDark = colorScheme.isDark;
          if (isDark != isDarkMode) {
            isDarkMode = isDark;
            renderer = TextSpanRenderer(
              null,
              isDark ? githubDarkTheme : githubTheme,
            );
            result.render(renderer);
          }
          return AlertDialog(
            title: Text(l10n.importConfirmPreview(title)),
            content: SingleChildScrollView(
              child: Text.rich(renderer.span!),
            ),
            actions: [
              TextButton(
                onPressed: Get.back,
                child: Text(
                  l10n.commonCancel,
                  style: TextStyle(color: colorScheme.outline),
                ),
              ),
              TextButton(
                onPressed: () => Get.back(result: true),
                child: Text(l10n.commonConfirm),
              ),
            ],
          );
        },
      );
    } else {
      executeImport = true;
    }
    if (executeImport ?? false) {
      try {
        await onImport(json);
        SmartDialog.showToast(l10n.importSucceeded);
      } catch (e) {
        SmartDialog.showToast(l10n.importFailed('$e'));
      }
    }
  } else {
    SmartDialog.showToast(l10n.importClipboardEmpty);
    return;
  }
}

Future<void> importFromLocalFile<T>(
  BuildContext context, {
  required FutureOr<void> Function(T json) onImport,
}) async {
  final l10n = context.l10n;
  final result = await FilePicker.pickFile(
    type: .custom,
    allowedExtensions: const ['json', 'txt'],
  );
  if (result != null) {
    final data = await result.xFile.readAsString();
    final T json;
    try {
      json = jsonDecode(data);
    } catch (e) {
      SmartDialog.showToast(l10n.importJsonParseFailed('$e'));
      return;
    }
    try {
      await onImport(json);
      SmartDialog.showToast(l10n.importSucceeded);
    } catch (e) {
      SmartDialog.showToast(l10n.importFailed('$e'));
    }
  }
}

void importFromInput<T>(
  BuildContext context, {
  required String title,
  required FutureOr<void> Function(T json) onImport,
}) {
  final l10n = context.l10n;
  final key = GlobalKey<FormFieldState<String>>();
  late T json;
  String? forceErrorText;

  showGlassDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.importInputTitle(title)),
      constraints: Style.dialogFixedConstraints,
      content: TextFormField(
        key: key,
        minLines: 4,
        maxLines: 12,
        autofocus: true,
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          errorMaxLines: 3,
        ),
        validator: (value) {
          if (forceErrorText != null) return forceErrorText;
          try {
            json = jsonDecode(value!) as T;
            return null;
          } catch (e) {
            return l10n.importJsonParseFailed('$e');
          }
        },
      ),
      actions: [
        TextButton(
          onPressed: Get.back,
          child: Text(
            l10n.commonCancel,
            style: TextStyle(
              color: ColorScheme.of(context).outline,
            ),
          ),
        ),
        TextButton(
          onPressed: () async {
            if (key.currentState?.validate() == true) {
              try {
                await onImport(json);
                Get.back();
                SmartDialog.showToast(l10n.importSucceeded);
                return;
              } catch (e) {
                forceErrorText = l10n.importFailed('$e');
              }
              key.currentState?.validate();
              forceErrorText = null;
            }
          },
          child: Text(l10n.commonConfirm),
        ),
      ],
    ),
  );
}

bool _archiveExportInProgress = false;

Future<void> _exportAllDataToArchive(BuildContext context) async {
  if (_archiveExportInProgress) return;
  _archiveExportInProgress = true;
  try {
    final l10n = context.l10n;
    final name =
        'ExPiliPlus_data_'
        '${DateFormatUtils.only0_9.format(DateTime.now())}.zip';
    if (PlatformUtils.isDesktop) {
      final path = await FilePicker.saveFile(
        fileName: name,
        bytes: Uint8List(0),
      );
      if (path == null) {
        SmartDialog.showToast(l10n.commonSaveCanceled);
        return;
      }
      try {
        final bytes = await ConfigArchive.exportBytes();
        await File.fromUri(path).writeAsBytes(bytes, flush: true);
      } catch (e) {
        SmartDialog.showToast(l10n.exportFailed(e.toString()));
        File.fromUri(path).tryDel();
        return;
      }
    } else {
      final Uint8List bytes;
      try {
        bytes = await ConfigArchive.exportBytes();
      } catch (e) {
        SmartDialog.showToast(l10n.exportFailed(e.toString()));
        return;
      }
      final path = await FilePicker.saveFile(
        fileName: name,
        bytes: bytes,
      );
      if (path == null) {
        SmartDialog.showToast(l10n.commonSaveCanceled);
      }
    }
  } finally {
    _archiveExportInProgress = false;
  }
}

/// Picks and imports the shared PiliPlus / ExPiliPlus archive format.
Future<ImportResult?> importAllDataFromArchive(BuildContext context) async {
  final l10n = context.l10n;
  try {
    final file = await FilePicker.pickFile(
      type: .custom,
      allowedExtensions: const ['zip'],
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (!context.mounted) return null;
    return await importArchiveBytes(context, bytes);
  } catch (_) {
    SmartDialog.showToast(l10n.archiveImportFailed);
    return null;
  }
}

/// Import a previously picked archive using the same review and safeguards
/// as Settings. Onboarding uses a single picker for both ZIP and JSON.
Future<ImportResult?> importArchiveBytes(
  BuildContext context,
  Uint8List bytes, {
  Future<bool> Function(String title, String message)? onConfirm,
}) async {
  final l10n = context.l10n;
  try {
    Future<bool> confirm(String title, String message) async {
      if (onConfirm != null) return onConfirm(title, message);
      if (!context.mounted) return false;
      return await showGlassDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(title),
              content: Text(message),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(l10n.commonCancel),
                ),
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(l10n.commonContinue),
                ),
              ],
            ),
          ) ??
          false;
    }

    if (!await confirm(l10n.importAllDataConfirm, l10n.importAllDataWarning)) {
      return null;
    }
    final result = await ConfigArchive.import(
      bytes,
      onWarning: (warning) => confirm(l10n.importArchiveWarning, warning),
    );
    if (result == null) return null;

    var message = result.message;
    if (result.settingsApplied || result.fontsApplied) {
      try {
        await refreshImportedSettings();
      } catch (_) {
        message = [
          if (message != null && message.isNotEmpty) message,
          l10n.archiveAppearanceRefreshFailed,
        ].join('\n');
      }
    }
    final appliedResult = ImportResult(
      appliedFiles: result.appliedFiles,
      message: message,
    );
    SmartDialog.showToast(
      !appliedResult.hasAppliedData
          ? l10n.archiveImportFailed
          : message == null || message.isEmpty
          ? l10n.importSucceeded
          : l10n.importArchivePartialSuccess(message),
    );
    return appliedResult;
  } catch (_) {
    SmartDialog.showToast(l10n.archiveImportFailed);
    return null;
  }
}

/// Applies restored appearance preferences to the running app.
Future<void> refreshImportedSettings() async {
  if (PlatformUtils.isDesktop) DesktopFeedLayout.instance.reload();
  PlPlayerController.instance?.filters = Pref.danmakuFilterRule;
  final font = Pref.appFontFamily;
  if (!font.isSystem) {
    if (AppFontManager.isDownloaded(font)) {
      await AppFontManager.load(font);
    } else {
      await GStorage.setting.delete(SettingBoxKey.appFontFamily);
    }
  }
  ScaledWidgetsFlutterBinding.instance.scaleFactor = Pref.uiScale;
  Get.changeThemeMode(ThemeUtils.themeMode = Pref.themeMode);
  // ignore: cascade_invocations
  Get.updateMyAppTheme();
  AppLocaleController.syncFromStorage();
}

Future<void> showDataImportExportDialog(BuildContext context) {
  final pageContext = context;
  return showGlassDialog(
    context: context,
    builder: (context) {
      const style = TextStyle(fontSize: 15);
      return SimpleDialog(
        clipBehavior: .hardEdge,
        title: Text(context.l10n.importExportAllData),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Text(context.l10n.archiveAccountPrivacy),
          ),
          DialogOption(
            child: Text(context.l10n.exportToArchive, style: style),
            onPressed: () {
              Get.back();
              _exportAllDataToArchive(pageContext);
            },
          ),
          DialogOption(
            child: Text(context.l10n.importFromArchive, style: style),
            onPressed: () {
              Get.back();
              importAllDataFromArchive(pageContext);
            },
          ),
        ],
      );
    },
  );
}

Future<void> showImportExportDialog<T>(
  BuildContext context, {
  required String title,
  required ValueGetter<String> onExport,
  required FutureOr<void> Function(T json) onImport,
  required ValueGetter<String> localFileName,
}) => showGlassDialog(
  context: context,
  builder: (context) {
    final l10n = context.l10n;
    const style = TextStyle(fontSize: 15);
    return SimpleDialog(
      clipBehavior: .hardEdge,
      title: Text(l10n.importExportTitle(title)),
      children: [
        DialogOption(
          child: Text(l10n.exportToClipboard, style: style),
          onPressed: () {
            Get.back();
            exportToClipBoard(onExport: onExport);
          },
        ),
        DialogOption(
          child: Text(l10n.exportToLocalFile, style: style),
          onPressed: () {
            Get.back();
            exportToLocalFile(onExport: onExport, localFileName: localFileName);
          },
        ),
        Divider(
          height: 1,
          color: ColorScheme.of(context).outline.withValues(alpha: 0.1),
        ),
        DialogOption(
          child: Text(l10n.importEnterManually, style: style),
          onPressed: () {
            Get.back();
            importFromInput<T>(context, title: title, onImport: onImport);
          },
        ),
        DialogOption(
          child: Text(l10n.importFromClipboard, style: style),
          onPressed: () {
            Get.back();
            importFromClipBoard<T>(
              context,
              title: title,
              onExport: onExport,
              onImport: onImport,
            );
          },
        ),
        DialogOption(
          child: Text(l10n.importFromLocalFile, style: style),
          onPressed: () {
            Get.back();
            importFromLocalFile<T>(context, onImport: onImport);
          },
        ),
      ],
    );
  },
);
