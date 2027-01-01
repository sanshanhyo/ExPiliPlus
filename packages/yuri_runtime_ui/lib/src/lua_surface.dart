import 'package:material_ui/material_ui.dart';
import 'package:yuri_runtime_ui/src/lua_body.dart';

/// The UI has no direct access to the interpreter, account data or services.
/// Hosts validate hook availability and authorize actions on every call.
abstract interface class LuaSurfaceHost {
  Listenable get changes;
  Object? token(String id);
  String? title(String id, {required bool page});
  Future<Object?> render(String id, {required bool page});
  Future<void> dispatch(
    String id,
    String action,
    Map<String, Object> input, {
    required bool Function() stillCurrent,
  });
}

Future<void> showLuaPage(
  BuildContext context,
  String id, {
  required LuaSurfaceHost host,
  bool widgetOnly = false,
  Widget unavailable = const SizedBox.shrink(),
}) async {
  final title = host.title(id, page: !widgetOnly);
  if (title == null) return;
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
                    title,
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
              child: LuaSurface(
                host: host,
                id: id,
                page: !widgetOnly,
                unavailable: unavailable,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// No raw HTML or links. Scripts can send data and actions only to themselves.
class LuaSurface extends StatefulWidget {
  const LuaSurface({
    super.key,
    required this.host,
    required this.id,
    this.page = false,
    this.unavailable = const SizedBox.shrink(),
  });
  final LuaSurfaceHost host;
  final Widget unavailable;
  final String id;
  final bool page;
  @override
  State<LuaSurface> createState() => _LuaSurfaceState();
}

class _LuaSurfaceState extends State<LuaSurface> {
  LuaSurfaceHost get _host => widget.host;
  Object? _model;
  int _epoch = 0;
  Object? _token;
  bool _busy = false;
  bool _loading = true;
  int _binding = 0;

  @override
  void initState() {
    super.initState();
    _host.changes.addListener(_onChanged);
    _refresh();
  }

  @override
  void didUpdateWidget(LuaSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changedHost = !identical(oldWidget.host, widget.host);
    if (changedHost) {
      oldWidget.host.changes.removeListener(_onChanged);
      _host.changes.addListener(_onChanged);
    }
    if (changedHost ||
        oldWidget.id != widget.id ||
        oldWidget.page != widget.page) {
      ++_binding;
      _busy = false;
      _loading = true;
      _model = null;
      _refresh();
    }
  }

  @override
  void dispose() {
    _host.changes.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    final token = _host.token(widget.id);
    if (_token != token) {
      if (token == null) {
        ++_epoch;
        ++_binding;
        _busy = false;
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
    _token = _host.token(widget.id);
    final epoch = ++_epoch;
    final result = await _host.render(widget.id, page: widget.page);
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
        _host.title(widget.id, page: true) != null) {
      await showLuaPage(
        context,
        widget.id,
        host: _host,
        unavailable: widget.unavailable,
      );
      return;
    }
    final binding = _binding;
    bool stillCurrent() => mounted && _binding == binding;
    setState(() => _busy = true);
    try {
      await _host.dispatch(
        widget.id,
        action,
        input,
        stillCurrent: stillCurrent,
      );
    } finally {
      if (stillCurrent()) setState(() => _busy = false);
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
      return widget.page ? widget.unavailable : const SizedBox.shrink();
    }
    final binding = _binding;
    final content = LuaBody(
      key: ValueKey((widget.id, widget.page, binding)),
      ownerLabel: _host.title(widget.id, page: widget.page) ?? 'Yuri Lua',
      model: _model,
      onAction: _busy
          ? null
          : (action, input) {
              if (mounted && _binding == binding) _dispatch(action, input);
            },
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
