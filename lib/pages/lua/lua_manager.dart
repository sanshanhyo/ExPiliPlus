import 'dart:async' show Timer;
import 'dart:convert';
import 'dart:typed_data' show BytesBuilder;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/pages/studio/studio_editor.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/services/lua/lua_contract.dart';
import 'package:yuri/services/lua/lua_examples.dart';
import 'package:yuri/services/lua/lua_external.dart';
import 'package:yuri/services/lua/lua_data_store.dart';
import 'package:yuri/services/lua/lua_input.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/lua/lua_surface.dart';

part 'lua_editor.dart';
part 'lua_options.dart';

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
            child: const Text('取消'),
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
  const LuaManager({super.key, this.mobile = false});

  final bool mobile;

  static const title = '脚本管理';
  static const icon = Icons.code_rounded;

  @override
  State<LuaManager> createState() => _LuaManagerState();
}

class _LuaManagerState extends State<LuaManager> {
  final _service = LuaService.instance;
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
    bool copy = false,
  }) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _LuaEditor(
      script: copy ? null : script,
      initial: copy
          ? copyLuaExample(script!.source)
          : source ??
                script?.source ??
                luaTemplate.replaceFirst('my_widget', _uniqueId()),
    ),
  );

  Future<void> _import() async {
    // iOS and Android may not associate .lua with a registered UTI/MIME type.
    // Check the chosen name and cap the stream before decoding instead.
    final file = await FilePicker.pickFile(
      type: widget.mobile ? FileType.any : FileType.custom,
      allowedExtensions: widget.mobile ? null : const ['lua'],
    );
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
      case 'copy':
        await _editor(script: script, copy: true);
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
        final ok = await _confirm(
          context,
          title: '删除「${script.name}」？',
          action: '删除',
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
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _service,
    builder: (context, _) {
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
          for (final builtIn in [false, true])
            if (scripts.any((s) => s.builtIn == builtIn)) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 18, 0, 9),
                child: Text(
                  builtIn ? '内置脚本' : '我的脚本',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Material(
                color: theme.colorScheme.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final script in scripts.where(
                      (s) => s.builtIn == builtIn,
                    ))
                      _row(script),
                  ],
                ),
              ),
            ],
        ],
      );
    },
  );

  Widget _row(LuaScript script) => LayoutBuilder(
    key: ValueKey('lua-row-${script.id}'),
    builder: (context, box) {
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final first = _hookIcons[script.hooks.firstOrNull];
      final compact = box.maxWidth < 480;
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
                      script.builtIn ? '查看源码' : '编辑源码',
                      Icons.code_rounded,
                    ),
                    if (script.builtIn)
                      _item('copy', '创建副本', Icons.copy_rounded),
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
                    if (!script.builtIn)
                      _item('delete', '删除脚本', Icons.delete_outline_rounded),
                  ],
                ),
                Switch(
                  key: ValueKey('lua-toggle-${script.id}'),
                  value: script.enabled,
                  onChanged: _busy
                      ? null
                      : (value) => _guard(() => _enable(script, value)),
                ),
              ],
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
