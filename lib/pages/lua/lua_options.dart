part of 'lua_manager.dart';

class _PermissionList extends StatelessWidget {
  const _PermissionList(this.permissions);
  final List<String> permissions;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    spacing: 8,
    children: [
      for (final item in permissions)
        Row(
          spacing: 10,
          children: [
            const Icon(Icons.shield_outlined, size: 17),
            Expanded(child: Text(_permissions[item] ?? item)),
          ],
        ),
      if (permissions.isEmpty) const Text('无额外权限'),
    ],
  );
}

class _LuaOptions extends StatefulWidget {
  const _LuaOptions({required this.script});
  final LuaScript script;

  @override
  State<_LuaOptions> createState() => _LuaOptionsState();
}

class _LuaOptionsState extends State<_LuaOptions> {
  late final _values = <String, Object>{
    for (final option in widget.script.options)
      option.key: widget.script.values[option.key] ?? option.value,
  };
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final script = widget.script;
    try {
      for (final option in script.options) {
        final original = script.values[option.key] ?? option.value;
        final next = _values[option.key]!;
        if (original != next) {
          await LuaService.instance.setOption(script.id, option.key, next);
        }
      }
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _errorText(error);
        _saving = false;
      });
    }
  }

  Widget _input(LuaOption item) {
    final value = _values[item.key]!;
    if (item.type == 'bool') {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(item.label),
        value: value as bool,
        onChanged: (v) => setState(() => _values[item.key] = v),
      );
    }
    if (item.type == 'number') {
      final n = (value as num).toDouble();
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(child: Text(item.label)),
              Text(n == n.roundToDouble() ? '${n.round()}' : '$n'),
            ],
          ),
          Slider(
            min: item.min,
            max: item.max,
            value: n.clamp(item.min, item.max),
            divisions: ((item.max - item.min) / item.step).round().clamp(
              1,
              10000,
            ),
            onChanged: (v) {
              final steps = ((v - item.min) / item.step).round();
              final stepped = (item.min + steps * item.step).clamp(
                item.min,
                item.max,
              );
              setState(
                () => _values[item.key] = double.parse(
                  stepped.toStringAsPrecision(12),
                ),
              );
            },
          ),
        ],
      );
    }
    return TextFormField(
      initialValue: value as String,
      maxLength: 160,
      decoration: InputDecoration(
        labelText: item.label,
        counterText: '',
        border: const OutlineInputBorder(),
      ),
      onChanged: (v) => _values[item.key] = v,
    );
  }

  @override
  Widget build(BuildContext context) {
    final script = widget.script;
    return AlertDialog(
      title: Text(script.name),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              if (script.description.isNotEmpty) Text(script.description),
              AbsorbPointer(
                absorbing: _saving,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 14,
                  children: [for (final item in script.options) _input(item)],
                ),
              ),
              if (LuaInput.entries(script).isNotEmpty) ...[
                const Divider(height: 1),
                Text('快捷键', style: Theme.of(context).textTheme.titleSmall),
                for (final action in LuaInput.entries(script).entries)
                  _LuaKeyButton(
                    script: script,
                    action: action.key,
                    title: action.value,
                  ),
              ],
              const Divider(height: 1),
              _PermissionList(script.permissions),
              if (_error case final error?) _ErrorRow(message: error),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(script.options.isEmpty ? '关闭' : '取消'),
        ),
        if (script.options.isNotEmpty)
          FilledButton(
            onPressed: _saving ? null : _save,
            child: const Text('保存'),
          ),
      ],
    );
  }
}

class _LuaKeyButton extends StatelessWidget {
  const _LuaKeyButton({
    required this.script,
    required this.action,
    required this.title,
  });
  final LuaScript script;
  final String action;
  final String title;

  Future<void> _record(BuildContext context) async {
    if (DesktopShortcutBindings.isRecording) return;
    DesktopShortcutBindings.setRecording(true);
    try {
      await showDialog<void>(
        context: context,
        builder: (_) =>
            _LuaRecorder(script: script, action: action, title: title),
      );
    } finally {
      DesktopShortcutBindings.setRecording(false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      LuaInput.instance,
      DesktopShortcutBindings.revision,
    ]),
    builder: (context, _) {
      final chord = LuaInput.instance.chord(script, action);
      return Row(
        spacing: 8,
        children: [
          Expanded(
            child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          Flexible(
            child: OutlinedButton(
              onPressed: () => _record(context),
              child: Text(
                chord?.label() ?? '未绑定',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style:
                    chord != null &&
                        !DesktopShortcutBindings.availableToPlugin(chord)
                    ? TextStyle(color: ColorScheme.of(context).error)
                    : null,
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _LuaRecorder extends StatefulWidget {
  const _LuaRecorder({
    required this.script,
    required this.action,
    required this.title,
  });
  final LuaScript script;
  final String action;
  final String title;
  @override
  State<_LuaRecorder> createState() => _LuaRecorderState();
}

class _LuaRecorderState extends State<_LuaRecorder> {
  DesktopShortcutChord? _candidate;
  String? _error;
  bool _saving = false;
  Future<void> _commit(DesktopShortcutChord? next) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await LuaInput.instance.assign(widget.script, widget.action, next);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = '无法保存快捷键';
          _saving = false;
        });
      }
    }
  }

  KeyEventResult _capture(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.synthesized ||
        DesktopShortcutChord.isModifierKey(event.logicalKey) ||
        event.logicalKey == LogicalKeyboardKey.tab) {
      return .ignored;
    }
    if (_saving) return .handled;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.pop(context);
      return .handled;
    }
    final candidate = DesktopShortcutChord.fromEvent(event);
    setState(() {
      _candidate = candidate;
      _error =
          LuaInput.instance.available(widget.script, widget.action, candidate)
          ? null
          : '快捷键已占用或不可用';
    });
    return .handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: _capture,
    child: AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Text(_candidate?.label() ?? '按下组合键'),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: ColorScheme.of(context).error),
            ),
        ],
      ),
      actions: [
        if (LuaInput.instance.chord(widget.script, widget.action) != null)
          TextButton(
            onPressed: _saving ? null : () => _commit(null),
            child: const Text('解绑'),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _saving || _error != null || _candidate == null
              ? null
              : () => _commit(_candidate),
          child: const Text('保存'),
        ),
      ],
    ),
  );
}
