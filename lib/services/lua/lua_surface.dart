import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/lua/lua_ui_contract.dart';

part 'lua_widgets.dart';
part 'lua_graphics.dart';
part 'lua_panels.dart';

typedef LuaUiAction = void Function(String action, Map<String, Object> input);

Future<void> openLuaPage(
  BuildContext context,
  String id, {
  bool widgetOnly = false,
}) async {
  final script = LuaService.instance
      .active(widgetOnly ? 'widget' : 'page')
      .where((s) => s.id == id)
      .firstOrNull;
  if (script == null) return;
  await showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.all(20),
      constraints: const BoxConstraints(maxWidth: 580, maxHeight: 600),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 10, 10, 10),
            child: Row(
              children: [
                Icon(
                  Icons.code_rounded,
                  size: 20,
                  color: ColorScheme.of(context).primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    script.name,
                    style: Theme.of(context).textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const CloseButton(),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: SingleChildScrollView(
              primary: false,
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
              child: LuaSurface(id: id, page: !widgetOnly),
            ),
          ),
        ],
      ),
    ),
  );
}

/// No raw HTML or links. Scripts can send data and actions only to themselves.
class LuaSurface extends StatefulWidget {
  const LuaSurface({super.key, required this.id, this.page = false});
  final String id;
  final bool page;
  @override
  State<LuaSurface> createState() => _LuaSurfaceState();
}

class _LuaSurfaceState extends State<LuaSurface> {
  final _host = LuaService.instance;
  Object? _model;
  int _epoch = 0;
  Object? _token;
  bool _busy = false;
  bool _loading = true;
  String get _hook => widget.page ? 'page' : 'widget';

  @override
  void initState() {
    super.initState();
    _host.addListener(_onChanged);
    _refresh();
  }

  @override
  void didUpdateWidget(LuaSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id || oldWidget.page != widget.page) {
      _loading = true;
      _model = null;
      _refresh();
    }
  }

  @override
  void dispose() {
    _host.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (_token != _host.surfaceToken(widget.id)) {
      if (_host.surfaceToken(widget.id) == null) {
        ++_epoch;
        _token = null;
        setState(() {
          _model = null;
          _loading = false;
        });
      } else {
        _refresh();
      }
    }
  }

  Future<void> _refresh() async {
    _token = _host.surfaceToken(widget.id);
    final epoch = ++_epoch;
    final result = await _host.call(widget.id, _hook, const {});
    if (!mounted || epoch != _epoch) return;
    setState(() {
      _loading = false;
      _model = result;
    });
  }

  Future<void> _dispatch(String action, Map<String, Object> input) async {
    if (_busy) return;
    if (action == 'open' &&
        !widget.page &&
        _host.active('page').any((e) => e.id == widget.id)) {
      await openLuaPage(context, widget.id);
      return;
    }
    setState(() => _busy = true);
    try {
      await _host.call(
        widget.id,
        'action',
        {'action': action, ...input},
        interactive: true,
        stillCurrent: () => mounted,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SizedBox(
        height: 48,
        child: Center(
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_model is! Map) {
      return widget.page ? const Text('页面暂不可用') : const SizedBox.shrink();
    }
    final content = LuaBody(
      key: ValueKey((widget.id, widget.page)),
      model: _model,
      onAction: _busy ? null : _dispatch,
    );
    if (widget.page) return content;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ColorScheme.of(context).surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: content,
      ),
    );
  }
}

/// Render only the bounded UI vocabulary. No application context, callbacks
/// or remote URL resolution are exposed to scripts.
class LuaBody extends StatelessWidget {
  const LuaBody({super.key, required this.model, this.onAction});
  final Object? model;
  final LuaUiAction? onAction;

  @override
  Widget build(BuildContext context) =>
      _LuaRenderer(Theme.of(context), onAction).build(model);
}

class _LuaRenderer {
  _LuaRenderer(this.theme, this.action);
  final ThemeData theme;
  final LuaUiAction? action;
  int _images = luaUiLimits['maxImages']!;
  int _draws = luaUiLimits['maxTotalGraphicsEntries']!;
  int _labels = luaUiLimits['maxCanvasLabels']!;
  int _points = luaUiLimits['maxTotalPathPoints']!;
  int _cells = luaUiLimits['maxTotalCells']!;
  int _remaining = luaUiLimits['maxNodes']!;
  ColorScheme get colors => theme.colorScheme;
  Widget build(Object? raw, [int depth = 0]) {
    if (raw is! Map || depth > luaUiLimits['maxDepth']! || --_remaining < 0) {
      return const SizedBox.shrink();
    }
    final text = raw['text'] is String
        ? String.fromCharCodes(
            (raw['text'] as String).runes.take(luaUiLimits['maxText']!),
          )
        : '';
    final id = raw['action'];
    final type = raw['type'];
    final children = raw['children'];
    final gap = _number(raw['gap'], 0, 48, 14);
    if (const {'box', 'align', 'transform', 'dialog', 'sheet'}.contains(type)) {
      return _wrapper(raw, text, build(raw['child'], depth + 1));
    }
    if (type == 'space') {
      return SizedBox(
        width: _number(raw['width'], 0, 96, 8),
        height: _number(raw['height'], 0, 96, 8),
      );
    }
    if (type == 'pixels') {
      return _images-- > 0 ? _pixelGrid(raw) : const SizedBox.shrink();
    }
    if (type == 'table') return _table(raw);
    if (const {
      'tile',
      'select',
      'choices',
      'checkbox',
      'reorder',
    }.contains(type)) {
      return _field(raw, text);
    }
    if (type == 'column' ||
        type == 'scroll' ||
        type == 'wrap' ||
        type == 'tabs' ||
        type == 'details' ||
        type == 'row' ||
        type == 'card' ||
        type == 'list' ||
        type == 'grid' ||
        type == 'stack') {
      final items = [
        if (children is List)
          for (final child in children.take(luaUiLimits['maxChildren']!))
            if (_remaining > 0) build(child, depth + 1),
      ];
      if (type == 'grid') {
        return _grid(items, _number(raw['columns'], 1, 6, 2).toInt());
      }
      if (type == 'stack') {
        return Stack(
          alignment: Alignment.center,
          children: items.isEmpty ? const [SizedBox.shrink()] : items,
        );
      }
      if (type == 'tabs') {
        final labels = _strings(raw['labels']);
        final count = math.min(labels.length, items.length);
        if (count == 0) return const SizedBox.shrink();
        return _LuaTabs(
          initial: _number(raw['index'], 1, count.toDouble(), 1).toInt() - 1,
          labels: labels.take(count).toList(),
          items: items,
          gap: gap,
          onChanged: action != null && _validAction(id)
              ? (index) => action!(id as String, {
                  'input': 'change',
                  'value': index + 1,
                })
              : null,
        );
      }
      if (type == 'row' || type == 'wrap') {
        return Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: _number(raw['gap'], 0, 48, 12),
          runSpacing: _number(raw['gap'], 0, 48, 8),
          children: items,
        );
      }
      final body = Column(
        mainAxisSize: MainAxisSize.min,
        spacing: gap,
        children: items,
      );
      if (type == 'scroll') {
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: _number(raw['height'], 48, 600, 240),
          ),
          child: SingleChildScrollView(primary: false, child: body),
        );
      }
      if (type == 'details') {
        return _LuaDetails(
          text: text,
          initial: raw['expanded'] == true,
          child: body,
        );
      }
      if (type == 'column' || type == 'list') return body;
      return Card(
        child: Padding(padding: const EdgeInsets.all(16), child: body),
      );
    }
    if (type == 'button' || type == 'link') {
      final canTap = _validAction(id) && action != null;
      final callback = canTap
          ? () => action!(id as String, const {'input': 'tap'})
          : null;
      final child = Text(text, maxLines: 2, overflow: TextOverflow.ellipsis);
      return type == 'button'
          ? FilledButton(onPressed: callback, child: child)
          : TextButton(onPressed: callback, child: child);
    }
    if (type == 'image') {
      return _images-- > 0 ? _image(raw) : const SizedBox.shrink();
    }
    if (type == 'chart' || type == 'canvas') return _graphics(raw);
    if (type == 'gesture') {
      return _gesture(raw, build(raw['child'], depth + 1), action);
    }
    if (type == 'slider' || type == 'switch' || type == 'input') {
      return _LuaControl(
        model: raw,
        text: text,
        action: action,
      );
    }
    if (type == 'icon') {
      return Icon(
        _icons[raw['name']] ?? Icons.circle_outlined,
        size: _number(raw['size'], 12, 64, 22),
        color: _ink(raw['color'], colors.primary),
        semanticLabel: text.isEmpty ? null : text,
      );
    }
    if (type == 'badge') {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: colors.secondaryContainer,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Text(
            text,
            style: theme.textTheme.labelLarge?.copyWith(
              color: colors.onSecondaryContainer,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }
    if (type == 'divider') return const Divider();
    if (type == 'progress') {
      final v = raw['value'];
      return LinearProgressIndicator(
        value: v is num ? v.clamp(0, 1).toDouble() : 0,
      );
    }
    if (type == 'dice') {
      return Wrap(
        spacing: 16,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          for (final side in ['left', 'right'])
            if (raw[side] is int)
              _die((raw[side] as int).clamp(1, 6), side == 'left'),
        ],
      );
    }
    final style = switch (type) {
      'title' => theme.textTheme.titleMedium,
      'metric' => theme.textTheme.headlineLarge?.copyWith(
        fontWeight: FontWeight.w700,
        color: colors.primary,
      ),
      _ => theme.textTheme.bodyMedium,
    };
    return Text(
      text,
      style: type == 'text'
          ? style?.copyWith(
              color: _ink(raw['color'], colors.onSurface),
              fontSize: _number(raw['size'], 10, 48, style.fontSize ?? 14),
              fontWeight: raw['bold'] == true ? FontWeight.w700 : null,
            )
          : style,
      textAlign: switch (raw['align']) {
        'start' => TextAlign.start,
        'end' => TextAlign.end,
        _ => TextAlign.center,
      },
      maxLines: _number(raw['lines'], 1, 12, 8).toInt(),
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _die(int n, bool left) {
    final color = left ? colors.primary : colors.tertiary;
    final ink = left ? colors.onPrimary : colors.onTertiary;
    final dots = const [
      <int>[],
      [4],
      [0, 8],
      [0, 4, 8],
      [0, 2, 6, 8],
      [0, 2, 4, 6, 8],
      [0, 2, 3, 5, 6, 8],
    ][n];
    return Semantics(
      label: '$n',
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        child: Container(
          key: ValueKey(n),
          width: 78,
          height: 78,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Stack(
            children: [
              for (final dot in dots)
                Align(
                  alignment: Alignment(
                    (dot % 3 - 1) * .57,
                    (dot ~/ 3 - 1) * .57,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ink,
                      shape: BoxShape.circle,
                    ),
                    child: const SizedBox.square(dimension: 11),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
