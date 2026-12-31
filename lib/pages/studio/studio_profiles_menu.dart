part of 'studio_editor.dart';

enum _ProfileAction { create, copy, rename, delete }

enum _Directions { both, portrait, landscape }

extension _ProfileMenu on _StudioEditorState {
  Future<void> _editProfile(Object action) async {
    if (action is _Directions) {
      if (action == _Directions.both) {
        if (_book.split) _changeBook(_book.link(_landscape));
      } else {
        _changeBook(
          _book.separate(),
          landscape: action == _Directions.landscape,
        );
      }
      return;
    }
    if (action is String) {
      _changeProfiles(_profiles.select(action));
      return;
    }
    if (action == _ProfileAction.delete) {
      _changeProfiles(_profiles.delete());
      return;
    }
    final rename = action == _ProfileAction.rename;
    final baseName = action == _ProfileAction.create
        ? '新布局'
        : '${_profiles.name} 副本';
    var name = rename ? _profiles.name : baseName;
    for (var i = 2; !rename && _profiles.layouts.containsKey(name); i++) {
      name = '$baseName $i';
    }
    final value = await showDialog<String>(
      context: context,
      builder: (context) => _ProfileNameDialog(
        initial: name,
        title: rename
            ? '重命名'
            : action == _ProfileAction.copy
            ? '复制布局'
            : '新建布局',
        names: _profiles.layouts.keys.toSet(),
      ),
    );
    if (!mounted || value == null) return;
    _changeProfiles(
      rename
          ? _profiles.rename(value)
          : _profiles.add(value, copy: action == _ProfileAction.copy),
    );
  }

  Widget _profilesMenu(double width) => PopupMenuButton<Object>(
    key: const ValueKey('studio-profiles'),
    tooltip: '布局方案',
    onSelected: _editProfile,
    itemBuilder: (_) => [
      if (StudioLayout.mobile) ...[
        for (final entry in const {
          _Directions.both: '横竖屏共用',
          _Directions.portrait: '竖屏布局',
          _Directions.landscape: '横屏布局',
        }.entries)
          CheckedPopupMenuItem<Object>(
            value: entry.key,
            checked: !_book.split
                ? entry.key == _Directions.both
                : entry.key ==
                      (_landscape
                          ? _Directions.landscape
                          : _Directions.portrait),
            child: Text(entry.value),
          ),
        const PopupMenuDivider(),
      ],
      for (final name in _profiles.layouts.keys)
        CheckedPopupMenuItem<Object>(
          value: name,
          checked: name == _profiles.name,
          child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      const PopupMenuDivider(),
      for (final entry in const {
        _ProfileAction.create: ('新建布局', Icons.add_rounded),
        _ProfileAction.copy: ('复制布局', Icons.copy_rounded),
        _ProfileAction.rename: ('重命名', Icons.edit_outlined),
        _ProfileAction.delete: ('删除布局', Icons.delete_outline_rounded),
      }.entries)
        PopupMenuItem<Object>(
          value: entry.key,
          enabled: switch (entry.key) {
            _ProfileAction.delete => _profiles.layouts.length > 1,
            _ProfileAction.rename => true,
            _ => _profiles.layouts.length < StudioProfiles.limit,
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Icon(entry.value.$2, size: 18),
              Text(entry.value.$1),
            ],
          ),
        ),
    ],
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (StudioLayout.mobile) ...[
            Icon(
              !_book.split
                  ? Icons.layers_outlined
                  : _landscape
                  ? Icons.stay_current_landscape
                  : Icons.stay_current_portrait,
              size: 18,
            ),
            if (width >= 346) ...[
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  _profiles.name,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ] else if (width >= 690)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: math.min(164, width - 600)),
              child: Text(
                _profiles.name,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else
            const Icon(Icons.layers_outlined, size: 18),
          const Icon(Icons.arrow_drop_down, size: 19),
        ],
      ),
    ),
  );
}

class _ProfileNameDialog extends StatefulWidget {
  const _ProfileNameDialog({
    required this.title,
    required this.initial,
    required this.names,
  });
  final String title;
  final String initial;
  final Set<String> names;
  @override
  State<_ProfileNameDialog> createState() => _ProfileNameDialogState();
}

class _ProfileNameDialogState extends State<_ProfileNameDialog> {
  late final _name = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );
  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    bool valid() {
      final text = _name.text.trim();
      return text.isNotEmpty &&
          text.length <= 64 &&
          !widget.names.contains(text);
    }

    void submit() {
      if (valid()) Navigator.of(context).pop(_name.text.trim());
    }

    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 32,
        decoration: const InputDecoration(counterText: ''),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: valid() ? submit : null,
          child: const Text('确定'),
        ),
      ],
    );
  }
}
