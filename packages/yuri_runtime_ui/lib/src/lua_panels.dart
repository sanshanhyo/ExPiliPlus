part of 'lua_body.dart';

String _short(Object? s, [int count = 120]) =>
    s is String ? String.fromCharCodes(s.runes.take(count)) : '';

List<String> _strings(Object? data, [int? limit]) => [
  if (data is List)
    for (final item in data.take(limit ?? luaUiLimits['maxOptions']!))
      if (item is String) _short(item),
];

Duration _motion(BuildContext context, Object? ms) {
  if (MediaQuery.disableAnimationsOf(context)) return Duration.zero;
  return Duration(
    milliseconds: _number(
      ms,
      0,
      luaUiLimits['maxMotionMs']!.toDouble(),
      0,
    ).toInt(),
  );
}

extension on _LuaRenderer {
  Widget _wrapper(Map raw, String text, Widget child) {
    switch (raw['type']) {
      case 'align':
        return Align(
          alignment: Alignment(
            _number(raw['x'], -1, 1, 0),
            _number(raw['y'], -1, 1, 0),
          ),
          child: child,
        );
      case 'box':
        final background = _ink(raw['color'], colors.surfaceContainer);
        return Builder(
          builder: (context) => AnimatedContainer(
            duration: _motion(context, raw['durationMs']),
            curve: Curves.easeOut,
            width: raw['width'] == null
                ? null
                : _number(raw['width'], 32, 1024, 240),
            padding: EdgeInsets.all(_number(raw['padding'], 0, 48, 12)),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(
                _number(raw['radius'], 0, 64, 12),
              ),
              gradient: raw['gradient'] == null
                  ? null
                  : LinearGradient(
                      colors: [background, _ink(raw['gradient'], background)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
              border: raw['border'] == null
                  ? null
                  : Border.all(
                      color: _ink(raw['border'], colors.outlineVariant),
                    ),
            ),
            child: child,
          ),
        );
      case 'transform':
        final opacity = _number(raw['opacity'], 0, 1, 1);
        return Builder(
          builder: (context) {
            final duration = _motion(context, raw['durationMs']);
            return ClipRect(
              child: IgnorePointer(
                ignoring: opacity < .1,
                child: AnimatedOpacity(
                  duration: duration,
                  opacity: opacity,
                  child: AnimatedScale(
                    duration: duration,
                    scale: _number(raw['scale'], .1, 2, 1),
                    child: AnimatedRotation(
                      duration: duration,
                      turns: _number(raw['turns'], -4, 4, 0),
                      child: child,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      default:
        return _LuaPopup(
          ownerLabel: ownerLabel,
          text: text,
          sheet: raw['type'] == 'sheet',
          child: child,
        );
    }
  }

  Widget _field(Map raw, String text) {
    final id = raw['action'];
    final enabled = action != null && _validAction(id);
    void commit(Object value) {
      if (enabled) action!(id as String, {'input': 'change', 'value': value});
    }

    final options = _strings(raw['options']);
    final selected = _number(
      raw['index'],
      1,
      math.max(1, options.length).toDouble(),
      1,
    ).toInt();
    final title = Text(text, maxLines: 2, overflow: TextOverflow.ellipsis);
    switch (raw['type']) {
      case 'tile':
        final subtitle = _short(raw['subtitle']);
        return InkWell(
          onTap: enabled
              ? () => action!(id as String, const {'input': 'tap'})
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (_icons[raw['icon']] case final icon?) Icon(icon),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title,
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      case 'checkbox':
        return Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Checkbox(
              value: raw['value'] == true,
              onChanged: enabled ? (v) => commit(v == true) : null,
            ),
            if (text.isNotEmpty) title,
          ],
        );
      case 'reorder':
        final items = _strings(raw['items'], luaUiLimits['maxRows']!);
        if (items.isEmpty) return const SizedBox.shrink();
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (text.isNotEmpty) title,
            SizedBox(
              height: math.min(
                items.length * 48.0,
                _number(
                  raw['height'],
                  48,
                  luaUiLimits['maxScrollHeight']!.toDouble(),
                  240,
                ),
              ),
              child: ReorderableListView.builder(
                primary: false,
                itemExtent: 48,
                buildDefaultDragHandles: false,
                itemCount: items.length,
                onReorderItem: (from, to) {
                  if (from != to) commit('${from + 1}:${to + 1}');
                },
                itemBuilder: (context, index) => ReorderableDragStartListener(
                  key: ValueKey(index),
                  index: index,
                  enabled: enabled,
                  child: Material(
                    type: MaterialType.transparency,
                    child: Row(
                      children: [
                        const Icon(Icons.drag_indicator, size: 18),
                        Expanded(
                          child: Text(
                            items[index],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      default:
        if (options.isEmpty) return const SizedBox.shrink();
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (text.isNotEmpty) title,
            if (raw['type'] == 'choices')
              Wrap(
                spacing: 6,
                children: [
                  for (var i = 0; i < options.length; i++)
                    ChoiceChip(
                      label: Text(options[i], overflow: TextOverflow.ellipsis),
                      selected: selected == i + 1,
                      onSelected: enabled ? (_) => commit(i + 1) : null,
                    ),
                ],
              )
            else
              PopupMenuButton<int>(
                enabled: enabled,
                initialValue: selected,
                onSelected: commit,
                itemBuilder: (_) => [
                  for (var i = 0; i < options.length; i++)
                    PopupMenuItem(
                      value: i + 1,
                      child: Text(
                        options[i],
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        options[selected - 1],
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const Icon(Icons.arrow_drop_down),
                    ],
                  ),
                ),
              ),
          ],
        );
    }
  }

  Widget _table(Map raw) {
    if (raw['rows'] is! List || _cells == 0) return const SizedBox.shrink();
    final rows = <List<String>>[];
    var columns = 0;
    for (final input in (raw['rows'] as List).take(luaUiLimits['maxRows']!)) {
      final row = _strings(input, luaUiLimits['maxColumns']!);
      if (row.isEmpty) continue;
      final width = math.max(columns, row.length);
      if ((rows.length + 1) * width > _cells) break;
      columns = width;
      rows.add(row);
    }
    if (columns == 0) return const SizedBox.shrink();
    _cells -= rows.length * columns;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.hasBoundedWidth ? box.maxWidth : 320.0;
        return SingleChildScrollView(
          primary: false,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: math.max(width, columns * 96.0),
            child: Table(
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              border: TableBorder(
                horizontalInside: BorderSide(color: colors.outlineVariant),
              ),
              children: [
                for (var i = 0; i < rows.length; i++)
                  TableRow(
                    decoration: i == 0 && raw['header'] == true
                        ? BoxDecoration(color: colors.surfaceContainerHigh)
                        : null,
                    children: [
                      for (var j = 0; j < columns; j++)
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            j < rows[i].length ? rows[i][j] : '',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: i == 0 && raw['header'] == true
                                ? theme.textTheme.labelLarge
                                : theme.textTheme.bodyMedium,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LuaTabs extends StatefulWidget {
  const _LuaTabs({
    required this.initial,
    required this.labels,
    required this.items,
    required this.gap,
    this.onChanged,
  });
  final int initial;
  final List<String> labels;
  final List<Widget> items;
  final double gap;
  final ValueChanged<int>? onChanged;
  @override
  State<_LuaTabs> createState() => _LuaTabsState();
}

class _LuaTabsState extends State<_LuaTabs> {
  late int _index = widget.initial;

  @override
  void didUpdateWidget(_LuaTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initial != widget.initial || _index >= widget.labels.length) {
      _index = widget.initial;
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: widget.gap,
    children: [
      Wrap(
        spacing: 6,
        children: [
          for (var i = 0; i < widget.labels.length; i++)
            ChoiceChip(
              label: Text(widget.labels[i], overflow: TextOverflow.ellipsis),
              selected: i == _index,
              onSelected: (_) {
                if (_index == i) return;
                setState(() => _index = i);
                widget.onChanged?.call(i);
              },
            ),
        ],
      ),
      KeyedSubtree(key: ValueKey(_index), child: widget.items[_index]),
    ],
  );
}

class _LuaDetails extends StatefulWidget {
  const _LuaDetails({
    required this.text,
    required this.child,
    required this.initial,
  });
  final String text;
  final Widget child;
  final bool initial;
  @override
  State<_LuaDetails> createState() => _LuaDetailsState();
}

class _LuaDetailsState extends State<_LuaDetails> {
  late bool _expanded = widget.initial;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      TextButton(
        onPressed: () => setState(() => _expanded = !_expanded),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(widget.text, maxLines: 2, overflow: TextOverflow.ellipsis),
            Icon(_expanded ? Icons.expand_less : Icons.expand_more),
          ],
        ),
      ),
      if (_expanded) widget.child,
    ],
  );
}

/// Only a real tap on a rendered control can open a modal. Its title bar and
/// dismiss button are always provided by the host. A removed plugin cannot
/// leave a stale modal or receive actions from its previous widget tree.
class _LuaPopup extends StatefulWidget {
  const _LuaPopup({
    required this.ownerLabel,
    required this.text,
    required this.sheet,
    required this.child,
  });
  final String text;
  final String ownerLabel;
  final bool sheet;
  final Widget child;
  @override
  State<_LuaPopup> createState() => _LuaPopupState();
}

class _LuaPopupState extends State<_LuaPopup> {
  ValueNotifier<Widget>? _live;
  ModalRoute<dynamic>? _route;

  @override
  void didUpdateWidget(_LuaPopup oldWidget) {
    super.didUpdateWidget(oldWidget);
    final live = _live;
    if (live == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && identical(live, _live)) live.value = widget.child;
    });
  }

  @override
  void dispose() {
    final route = _route;
    if (route != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) route.navigator?.removeRoute(route);
      });
    }
    super.dispose();
  }

  Future<void> _open() async {
    if (_live != null) return;
    final parent = _LuaModalLevel.maybeOf(context);
    if (parent >= luaUiLimits['maxOverlays']!) return;
    final live = ValueNotifier(widget.child);
    _live = live;
    final name = widget.ownerLabel;
    Widget content(BuildContext ctx) {
      _route = ModalRoute.of(ctx);
      return SafeArea(
        child: _LuaModalLevel(
          level: parent + 1,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
                child: Row(
                  children: [
                    const Icon(Icons.code_rounded, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        name,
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
                  padding: const EdgeInsets.all(16),
                  child: ValueListenableBuilder(
                    valueListenable: live,
                    builder: (_, child, _) => child,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    try {
      if (widget.sheet) {
        await showModalBottomSheet<void>(
          context: context,
          useSafeArea: true,
          builder: content,
        );
      } else {
        await showDialog<void>(
          context: context,
          builder: (ctx) => Dialog(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
            clipBehavior: Clip.antiAlias,
            child: content(ctx),
          ),
        );
      }
    } finally {
      _route = null;
      _live = null;
      live.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: _open,
    child: Text(widget.text, maxLines: 2, overflow: TextOverflow.ellipsis),
  );
}

class _LuaModalLevel extends InheritedWidget {
  const _LuaModalLevel({required this.level, required super.child});
  final int level;
  static int maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_LuaModalLevel>()?.level ?? 0;
  @override
  bool updateShouldNotify(_LuaModalLevel oldWidget) => oldWidget.level != level;
}
