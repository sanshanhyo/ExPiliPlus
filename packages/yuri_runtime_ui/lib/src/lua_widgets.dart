part of 'lua_body.dart';

double _number(Object? value, double min, double max, double fallback) =>
    value is num && value.isFinite
    ? value.toDouble().clamp(min, max)
    : fallback;

bool _validAction(Object? value) =>
    value is String &&
    value.length <= luaUiLimits['maxAction']! &&
    value.trim().isNotEmpty &&
    !RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]').hasMatch(value);

const _icons = {
  'play': Icons.play_arrow_rounded,
  'pause': Icons.pause_rounded,
  'favorite': Icons.favorite_rounded,
  'star': Icons.star_rounded,
  'home': Icons.home_rounded,
  'clock': Icons.schedule_rounded,
  'chart': Icons.bar_chart_rounded,
  'check': Icons.check_rounded,
  'add': Icons.add_rounded,
  'remove': Icons.remove_rounded,
  'refresh': Icons.refresh_rounded,
  'bookmark': Icons.bookmark_rounded,
  'info': Icons.info_outline_rounded,
  'settings': Icons.settings_rounded,
};

Widget _grid(List<Widget> items, int columns) => LayoutBuilder(
  builder: (_, box) {
    final width = box.hasBoundedWidth ? box.maxWidth : 320.0;
    final count = math.min(columns, math.max(1, (width / 56).floor()));
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.start,
      children: [
        for (final item in items)
          SizedBox(width: (width - (count - 1) * 8) / count, child: item),
      ],
    );
  },
);

// Only the script's own hit region can register pointer actions. No raw
// pointer stream, screen coordinates, device IDs or ambient gestures.
Widget _gesture(Map raw, Widget child, LuaUiAction? action) {
  final state = <String, String>{
    for (final key in const [
      'tap',
      'doubleTap',
      'secondaryTap',
      'longPress',
      'swipeLeft',
      'swipeRight',
      'swipeUp',
      'swipeDown',
    ])
      if (_validAction(raw[key])) key: raw[key] as String,
  };
  final horizontal =
      state.containsKey('swipeLeft') || state.containsKey('swipeRight');
  final vertical =
      state.containsKey('swipeUp') || state.containsKey('swipeDown');
  return Builder(
    builder: (context) {
      void send(String input, Offset point) {
        final id = state[input];
        if (id == null || action == null || !context.mounted) return;
        final size = context.size;
        if (size == null || size.isEmpty) return;
        action(id, {
          'input': input,
          'x': (point.dx / size.width).clamp(0.0, 1.0),
          'y': (point.dy / size.height).clamp(0.0, 1.0),
        });
      }

      Offset doublePoint = Offset.zero;
      Offset start = Offset.zero;
      void begin(DragStartDetails details) => start = details.localPosition;
      void end(DragEndDetails details) {
        final delta = details.localPosition - start;
        if (delta.distance < 24) return;
        final key = delta.dx.abs() >= delta.dy.abs()
            ? (delta.dx > 0 ? 'swipeRight' : 'swipeLeft')
            : (delta.dy > 0 ? 'swipeDown' : 'swipeUp');
        send(key, details.localPosition);
      }

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: state.containsKey('tap')
            ? (d) => send('tap', d.localPosition)
            : null,
        onDoubleTapDown: state.containsKey('doubleTap')
            ? (d) => doublePoint = d.localPosition
            : null,
        onDoubleTap: state.containsKey('doubleTap')
            ? () => send('doubleTap', doublePoint)
            : null,
        onSecondaryTapUp: state.containsKey('secondaryTap')
            ? (d) => send('secondaryTap', d.localPosition)
            : null,
        onLongPressStart: state.containsKey('longPress')
            ? (d) => send('longPress', d.localPosition)
            : null,
        onHorizontalDragStart: horizontal ? begin : null,
        onHorizontalDragEnd: horizontal ? end : null,
        onVerticalDragStart: vertical ? begin : null,
        onVerticalDragEnd: vertical ? end : null,
        child: child,
      );
    },
  );
}

String _inputText(String value) {
  final limit = luaUiLimits['maxInput']!;
  if (value.length <= limit) return value;
  final safe = (value.codeUnitAt(limit - 1) & 0xfc00) == 0xd800
      ? limit - 1
      : limit;
  return value.substring(0, safe);
}

class _LuaControl extends StatefulWidget {
  const _LuaControl({required this.model, required this.text, this.action});
  final Map model;
  final String text;
  final LuaUiAction? action;

  @override
  State<_LuaControl> createState() => _LuaControlState();
}

class _LuaControlState extends State<_LuaControl> {
  double? _drag;
  @override
  Widget build(BuildContext context) {
    final raw = widget.model;
    final id = raw['action'];
    final enabled = _validAction(id) && widget.action != null;
    void send(Object value, [String input = 'change']) {
      if (enabled) {
        widget.action!(id as String, {'input': input, 'value': value});
      }
    }

    final value = raw['value'];
    if (raw['type'] == 'input') {
      final initial = value is String ? _inputText(value) : '';
      return TextFormField(
        key: ValueKey((id, initial)),
        initialValue: initial,
        enabled: enabled,
        maxLength: luaUiLimits['maxInput']!,
        enableSuggestions: false,
        autocorrect: false,
        autofillHints: null,
        decoration: InputDecoration(
          labelText: widget.text.isEmpty ? null : widget.text,
          counterText: '',
          border: const OutlineInputBorder(),
        ),
        onFieldSubmitted: (v) => send(_inputText(v), 'submit'),
      );
    }
    final slider = raw['type'] == 'slider';
    final min = _number(raw['min'], -1e6, 1e6, 0);
    final max = _number(raw['max'], -1e6, 1e6, 100);
    if (slider && min >= max) return const SizedBox.shrink();
    final current = slider ? _number(_drag ?? value, min, max, min) : 0.0;
    final divisions = _number(raw['divisions'], 0, 1000, 0).toInt();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.text.isNotEmpty)
          Text(widget.text, maxLines: 2, overflow: TextOverflow.ellipsis),
        if (slider)
          Slider(
            value: current,
            min: min,
            max: max,
            divisions: divisions > 0 ? divisions : null,
            label: current.toStringAsFixed(2),
            onChanged: enabled ? (v) => setState(() => _drag = v) : null,
            onChangeEnd: (v) {
              setState(() => _drag = null);
              send(v);
            },
          )
        else
          Switch(value: value == true, onChanged: enabled ? send : null),
      ],
    );
  }
}
