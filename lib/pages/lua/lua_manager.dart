import 'dart:async' show Timer;
import 'dart:convert';
import 'dart:typed_data' show BytesBuilder;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/pages/studio/studio_editor.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/services/lua/lua_contract.dart';
import 'package:yuri/services/lua/workshop_catalog.dart';
import 'package:yuri/services/lua/lua_external.dart';
import 'package:yuri/services/lua/lua_data_store.dart';
import 'package:yuri/services/lua/lua_input.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/lua/lua_surface.dart';

part 'lua_editor.dart';
part 'lua_options.dart';
part 'lua_workshop.dart';
part 'lua_submission.dart';

const _permissions = luaPermissionLabels;
const _hookIcons = {
  'content': Icons.filter_alt_outlined,
  'widget': Icons.widgets_outlined,
  'page': Icons.web_asset_rounded,
  'action': Icons.bolt_rounded,
  'card': Icons.view_agenda_outlined,
  'filter': Icons.filter_alt_outlined,
  'player': Icons.smart_display_outlined,
  'button': Icons.play_circle_outline,
  'playerMenu': Icons.menu_open_rounded,
  'videoMenu': Icons.menu_open_rounded,
  'commentMenu': Icons.menu_open_rounded,
  'timer': Icons.timer_outlined,
  'progress': Icons.timelapse,
  'danmaku': Icons.filter_alt_outlined,
  'subtitle': Icons.subtitles_outlined,
  'comments': Icons.filter_alt_outlined,
};
const _areas = {
  'widget': ('首页布局', StudioArea.home),
  'page': ('侧边栏布局', StudioArea.sidebar),
  'card': ('视频卡片布局', StudioArea.card),
  'button': ('播放器布局', StudioArea.player),
};

const _sourceLimit = 64 * 1024;

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String action,
  Widget? content,
  bool destructive = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: content,
        scrollable: true,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.commonCancel),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ==
    true;

String _errorText(Object error) {
  final value = switch (error) {
    FormatException(:final message) || StateError(:final message) => message,
    _ => error.toString(),
  };
  return value.length > 400 ? '${value.substring(0, 400)}…' : value;
}

class LuaManager extends StatefulWidget {
  const LuaManager({super.key, this.mobile = false, this.catalog});

  final WorkshopCatalog? catalog;

  final bool mobile;

  static const title = '脚本管理';
  static const icon = Icons.code_rounded;

  @override
  State<LuaManager> createState() => _LuaManagerState();
}

class _LuaManagerState extends State<LuaManager> {
  final _service = LuaService.instance;
  late final WorkshopCatalog _catalog =
      widget.catalog ?? WorkshopCatalog.instance;
  bool _workshop = false;
  bool _busy = false;
  String? _error;

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = _errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _enable(LuaScript script, bool enable) async {
    final account = _service.accountEpoch;
    if (enable && script.permissions.isNotEmpty) {
      final granted = await _confirm(
        context,
        title: '启用「${script.name}」？',
        action: '允许并启用',
        content: _PermissionList(script),
      );
      if (!granted || !mounted) return;
    }
    if (account != _service.accountEpoch) throw StateError('账号已切换，请重新授权');
    if (!_service.scripts.contains(script)) throw StateError('脚本已更新');
    await _service.setEnabled(script.id, enable, approved: enable);
  }

  Future<void> _editor({
    LuaScript? script,
    String? source,
  }) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _LuaEditor(
      script: script,
      initial: source ?? script?.source ?? '',
    ),
  );

  Future<void> _details(WorkshopEntry plugin) async {
    final installed = await showDialog<bool>(
      context: context,
      builder: (_) => _WorkshopDetails(entry: plugin, catalog: _catalog),
    );
    if (mounted && installed == true) {
      setState(() => _workshop = false);
    }
  }

  Future<PlatformFile?> _pickLuaFile() {
    // iOS and Android may not associate .lua with a registered UTI/MIME type.
    // Check the chosen name and cap the stream before decoding instead.
    return FilePicker.pickFile(
      type: widget.mobile ? FileType.any : FileType.custom,
      allowedExtensions: widget.mobile ? null : const ['lua'],
    );
  }

  Future<void> _import() async {
    final file = await _pickLuaFile();
    if (file == null || !mounted) return;
    if (file.extension?.toLowerCase() != 'lua') {
      throw const FormatException('仅支持 .lua 文件');
    }
    if ((file.lengthSync() ?? 0) > _sourceLimit) {
      throw const FormatException('脚本超过 64 KB');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in file.readAsByteStream()) {
      if (bytes.length + chunk.length > _sourceLimit) {
        throw const FormatException('脚本超过 64 KB');
      }
      bytes.add(chunk);
    }
    final text = utf8.decode(bytes.takeBytes());
    if (mounted) await _editor(source: text);
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    final PlatformFile? file;
    final String source;
    try {
      file = await _pickLuaFile();
      if (file == null || !mounted) return;
      source = await _submissionSource(context, file);
    } on FormatException {
      rethrow;
    } catch (_) {
      throw StateError(l10n.workshopSubmitPickerError);
    }
    if (!mounted) return;
    final accept = await _confirm(
      context,
      title: l10n.workshopSubmitTitle,
      action: l10n.workshopSubmitAction,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Text(
            file.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          Text(l10n.workshopSubmitConsent),
        ],
      ),
    );
    if (!accept || !mounted) return;
    // Never place source, paths or private data in the URL or logs.
    try {
      await Clipboard.setData(ClipboardData(text: source));
    } catch (_) {
      throw StateError(l10n.workshopSubmitClipboardError);
    }
    if (!mounted) return;
    try {
      if (await launchUrl(
        _submissionUri,
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // Leave a selectable manual link when no browser is available.
    }
    throw StateError('${l10n.workshopSubmitLaunchError}\n$_submissionUri');
  }

  Future<void> _export(LuaScript script) async {
    await FilePicker.saveFile(
      fileName: '${script.id}.lua',
      bytes: utf8.encode(script.source),
    );
  }

  Future<void> _menu(LuaScript script, String action) async {
    switch (action) {
      case 'edit':
        await _editor(script: script);
      case 'rollback':
        final ok = await _confirm(
          context,
          title: '回退「${script.name}」至 v${script.rollbackVersion}？',
          action: '回退并停用',
        );
        if (ok && mounted && _service.scripts.contains(script)) {
          await _service.rollbackWorkshop(script.id);
        }
      case 'exportData':
        final directory = _service.dataDirectory(script.id);
        if (directory == null) return;
        final ok = await _confirm(
          context,
          title: '导出「${script.name}」当前账号的数据库？',
          action: '导出',
        );
        if (!ok ||
            !mounted ||
            directory.path != _service.dataDirectory(script.id)?.path) {
          return;
        }
        final bytes = await exportLuaDatabase(directory);
        if (!mounted ||
            directory.path != _service.dataDirectory(script.id)?.path) {
          return;
        }
        await FilePicker.saveFile(
          fileName: '${script.id}.data.json',
          bytes: bytes,
        );
      case 'export':
        await _export(script);
      case 'options':
        await showDialog<void>(
          context: context,
          builder: (_) => _LuaOptions(script: script, mobile: widget.mobile),
        );
      case 'delete':
        final verb = script.workshopDigest == null ? '删除' : '卸载';
        final ok = await _confirm(
          context,
          title: '$verb「${script.name}」？',
          action: verb,
          destructive: true,
        );
        if (mounted && ok) await _service.remove(script.id);
      case 'clear':
        final ok = await _confirm(
          context,
          title: '清空「${script.name}」的运行数据？',
          action: '清空',
          destructive: true,
        );
        if (mounted && ok) await _service.clearState(script.id);
      default:
        if (_areas[action] case final item?) {
          await StudioButton.open(context, initialArea: item.$2);
        }
    }
  }

  Future<void> _logs() => showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      constraints: const BoxConstraints(maxWidth: 700, maxHeight: 520),
      insetPadding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _toolbar(context, '运行日志', () => Navigator.pop(context)),
          const Divider(height: 1),
          Expanded(
            child: ListenableBuilder(
              listenable: _service,
              builder: (context, _) {
                final messages = _service.logs;
                if (messages.isEmpty) return const Center(child: Text('暂无记录'));
                return SelectionArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Text(messages.join('\n\n'), style: _mono),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: _WorkshopTabs(
          workshop: _workshop,
          onUpload: _busy ? null : () => _guard(_submit),
          onSelect: _busy
              ? null
              : (tab) {
                  if (_workshop == tab) return;
                  setState(() {
                    _workshop = tab;
                    _error = null;
                  });
                  if (tab &&
                      !_catalog.loading &&
                      (!_catalog.loaded ||
                          (widget.catalog == null && _catalog.offline))) {
                    _catalog.refresh();
                  }
                },
        ),
      ),
      if (_workshop && _error != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _ErrorRow(
            message: _error!,
            clear: () => setState(() => _error = null),
          ),
        ),
      Expanded(
        child: ListenableBuilder(
          listenable: Listenable.merge([_service, _catalog]),
          builder: (context, _) => _workshop
              ? _WorkshopList(catalog: _catalog, open: _details)
              : _installed(context),
        ),
      ),
    ],
  );

  Widget _installed(BuildContext context) {
    final scripts = _service.scripts;
    final enabled = scripts.where((s) => s.enabled).length;
    final theme = Theme.of(context);
    return ListView(
      key: const PageStorageKey('lua-scripts'),
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        24 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      children: [
        LayoutBuilder(
          builder: (context, box) => Row(
            spacing: 6,
            children: [
              Expanded(
                child: Text(
                  '已启用 $enabled / ${scripts.length}',
                  style: theme.textTheme.labelLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: '运行日志',
                onPressed: _logs,
                icon: const Icon(Icons.receipt_long_outlined, size: 19),
              ),
              if (box.maxWidth < 355)
                IconButton(
                  tooltip: '导入脚本',
                  onPressed: _busy ? null : () => _guard(_import),
                  icon: const Icon(Icons.file_open_outlined, size: 20),
                )
              else
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _guard(_import),
                  icon: const Icon(Icons.file_open_outlined, size: 17),
                  label: const Text('导入'),
                ),
              FilledButton.icon(
                key: const ValueKey('lua-new'),
                onPressed: _busy ? null : () => _guard(_editor),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('新建'),
              ),
            ],
          ),
        ),
        if (_error case final error?)
          _ErrorRow(
            message: error,
            clear: () => setState(() => _error = null),
          ),
        const SizedBox(height: 14),
        if (scripts.isEmpty)
          const _WorkshopEmpty(icon: Icons.extension_outlined, label: '暂无已安装脚本')
        else
          Material(
            color: theme.colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [for (final script in scripts) _row(script)],
            ),
          ),
      ],
    );
  }

  Widget _row(LuaScript script) => LayoutBuilder(
    key: ValueKey('lua-row-${script.id}'),
    builder: (context, box) {
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final first = _hookIcons[script.hooks.firstOrNull];
      final compact = box.maxWidth < 480;
      final update = script.workshopDigest == null
          ? null
          : _catalog.plugins
                .where(
                  (e) =>
                      e.id == script.id &&
                      e.compatible &&
                      e.newerThan(script.version),
                )
                .firstOrNull;
      final hasPage = script.hooks.contains('page');
      final canOpen =
          script.enabled &&
          (hasPage || widget.mobile && script.hooks.contains('widget'));
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: 4,
              children: [
                if (!compact)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: CircleAvatar(
                      backgroundColor: colors.secondaryContainer,
                      foregroundColor: colors.onSecondaryContainer,
                      radius: 19,
                      child: Icon(first ?? LuaManager.icon, size: 19),
                    ),
                  ),
                Expanded(
                  child: InkWell(
                    onTap: () => _guard(() => _menu(script, 'options')),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          Text(
                            script.name,
                            style: theme.textTheme.titleSmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            [
                              'v${script.version}',
                              for (final h in script.hooks)
                                luaHookLabels[h] ?? h,
                            ].join('  /  '),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (canOpen)
                  TextButton(
                    key: ValueKey('lua-open-${script.id}'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(42, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    onPressed: _busy
                        ? null
                        : () => openLuaPage(
                            context,
                            script.id,
                            widgetOnly: !hasPage,
                          ),
                    child: const Text('打开'),
                  ),
                if (!compact && script.options.isNotEmpty)
                  IconButton(
                    tooltip: '脚本设置',
                    onPressed: () => _guard(() => _menu(script, 'options')),
                    icon: const Icon(Icons.tune, size: 19),
                  ),
                PopupMenuButton<String>(
                  key: ValueKey('lua-menu-${script.id}'),
                  tooltip: '更多',
                  enabled: !_busy,
                  icon: const Icon(Icons.more_horiz),
                  onSelected: (value) => _guard(() => _menu(script, value)),
                  itemBuilder: (_) => [
                    _item('options', '设置与权限', Icons.tune_rounded),
                    _item(
                      'edit',
                      script.workshopDigest != null ? '查看源码' : '编辑源码',
                      Icons.code_rounded,
                    ),
                    if (script.canRollback)
                      _item(
                        'rollback',
                        '回退至 v${script.rollbackVersion}',
                        Icons.history,
                      ),
                    _item('export', '导出脚本', Icons.file_download_outlined),
                    if (_service.dataDirectory(script.id) != null)
                      _item('exportData', '导出数据库', Icons.table_rows_outlined),
                    if (script.enabled)
                      for (final hook in script.hooks)
                        if (_areas[hook] case final area?)
                          _item(
                            hook,
                            widget.mobile && area.$2 == StudioArea.sidebar
                                ? '导航栏布局'
                                : area.$1,
                            StudioButton.icon,
                          ),
                    const PopupMenuDivider(),
                    _item('clear', '清空运行数据', Icons.cleaning_services_outlined),
                    _item(
                      'delete',
                      script.workshopDigest == null ? '删除脚本' : '卸载',
                      Icons.delete_outline_rounded,
                    ),
                  ],
                ),
                Switch(
                  key: ValueKey('lua-toggle-${script.id}'),
                  value: script.enabled,
                  onChanged: _busy || script.revoked
                      ? null
                      : (value) => _guard(() => _enable(script, value)),
                ),
              ],
            ),
            if (script.revoked)
              Text('此版本已撤销', style: TextStyle(color: colors.error)),
            if (update != null)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  icon: const Icon(Icons.system_update_alt, size: 18),
                  label: Text('更新至 v${update.version}'),
                  onPressed: _busy ? null : () => _details(update),
                ),
              ),
            if (script.error case final error?) _ErrorRow(message: error),
          ],
        ),
      );
    },
  );

  PopupMenuItem<String> _item(String value, String title, IconData icon) =>
      PopupMenuItem(
        value: value,
        child: Row(
          spacing: 12,
          children: [
            Icon(icon, size: 18),
            Flexible(child: Text(title)),
          ],
        ),
      );
}

class _ErrorRow extends StatelessWidget {
  const _ErrorRow({required this.message, this.clear});
  final String message;
  final VoidCallback? clear;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: SelectableText(
            message,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
            maxLines: 3,
          ),
        ),
      ),
      if (clear != null)
        IconButton(
          icon: const Icon(Icons.close, size: 17),
          onPressed: clear,
          tooltip: '关闭',
        ),
    ],
  );
}

Widget _toolbar(BuildContext context, String title, VoidCallback close) =>
    Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            tooltip: '关闭',
            onPressed: close,
            icon: const Icon(Icons.close, size: 20),
          ),
        ],
      ),
    );
