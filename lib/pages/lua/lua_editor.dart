part of 'lua_manager.dart';

const _mono = TextStyle(fontFamily: 'Menlo', fontSize: 13, height: 1.55);

class _LuaEditor extends StatefulWidget {
  const _LuaEditor({required this.initial, this.script, this.readOnlyTitle});
  final String initial;
  final String? readOnlyTitle;
  final LuaScript? script;

  @override
  State<_LuaEditor> createState() => _LuaEditorState();
}

class _LuaEditorState extends State<_LuaEditor> {
  late final _source = TextEditingController(text: widget.initial);
  final _scroll = ScrollController();
  bool _saving = false;
  bool _confirming = false;
  String? _error;
  bool get _readOnly =>
      widget.script?.workshopDigest != null || widget.readOnlyTitle != null;

  @override
  void dispose() {
    _source.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (_saving || _confirming) return;
    if (_source.text != widget.initial) {
      _confirming = true;
      final discard = await _confirm(
        context,
        title: '放弃未保存的修改？',
        action: '放弃',
        destructive: true,
      );
      _confirming = false;
      if (!discard || !mounted) return;
    }
    Navigator.pop(context);
  }

  Future<void> _save() async {
    if (_saving || _readOnly || _confirming) return;
    final text = _source.text;
    if (utf8.encode(text).length > _sourceLimit) {
      setState(() => _error = '脚本超过 64 KB');
      return;
    }
    if (widget.script != null && text == widget.initial) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await LuaService.instance.save(text, replaceId: widget.script?.id);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _errorText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyS, meta: true): _save,
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
        },
        child: Dialog(
          constraints: const BoxConstraints(maxWidth: 960, maxHeight: 710),
          insetPadding: const EdgeInsets.all(14),
          clipBehavior: Clip.antiAlias,
          child: SizedBox.expand(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _toolbar(
                  context,
                  widget.readOnlyTitle ?? widget.script?.name ?? '新建脚本',
                  _close,
                ),
                const Divider(height: 1),
                Expanded(
                  child: ColoredBox(
                    color: scheme.surfaceContainerLowest,
                    child: Scrollbar(
                      controller: _scroll,
                      child: TextField(
                        key: const ValueKey('lua-source'),
                        controller: _source,
                        scrollController: _scroll,
                        autofocus: !_readOnly,
                        readOnly: _readOnly || _saving,
                        maxLines: null,
                        minLines: null,
                        expands: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        textAlignVertical: TextAlignVertical.top,
                        smartDashesType: SmartDashesType.disabled,
                        smartQuotesType: SmartQuotesType.disabled,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                        style: _mono.copyWith(color: scheme.onSurface),
                        decoration: const InputDecoration(
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.all(18),
                        ),
                      ),
                    ),
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: _error != null
                            ? _ErrorRow(message: _error!)
                            : Text(
                                _readOnly ? 'Lua    只读' : 'Lua',
                                style: _mono,
                              ),
                      ),
                      if (_readOnly)
                        TextButton.icon(
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          onPressed: () => Clipboard.setData(
                            ClipboardData(text: _source.text),
                          ),
                          label: const Text('复制源码'),
                        )
                      else ...[
                        TextButton(
                          onPressed: _saving ? null : _close,
                          child: const Text('取消'),
                        ),
                        FilledButton(
                          key: const ValueKey('lua-save'),
                          onPressed: _saving ? null : _save,
                          child: Text(
                            widget.script?.enabled == true ? '保存并停用' : '保存',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
