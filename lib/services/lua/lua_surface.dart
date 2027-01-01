import 'package:material_ui/material_ui.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri_runtime_ui/yuri_runtime_ui.dart' as ui;

export 'package:yuri_runtime_ui/yuri_runtime_ui.dart' show LuaBody, LuaUiAction;

/// Connect the renderer to the app's active plugin records and invocation policy.
class _YuriSurfaceHost implements ui.LuaSurfaceHost {
  const _YuriSurfaceHost();

  LuaService get _service => LuaService.instance;

  @override
  Listenable get changes => _service;

  @override
  Object? token(String id) => _service.surfaceToken(id);

  @override
  String? title(String id, {required bool page}) =>
      _service.activeScript(id, page ? 'page' : 'widget')?.name;

  @override
  Future<Object?> render(String id, {required bool page}) =>
      _service.call(id, page ? 'page' : 'widget', const {});

  @override
  Future<void> dispatch(
    String id,
    String action,
    Map<String, Object> input, {
    required bool Function() stillCurrent,
  }) async {
    await _service.call(
      id,
      'action',
      {'action': action, ...input},
      interactive: true,
      stillCurrent: stillCurrent,
    );
  }
}

Future<void> openLuaPage(
  BuildContext context,
  String id, {
  bool widgetOnly = false,
}) => ui.showLuaPage(
  context,
  id,
  host: const _YuriSurfaceHost(),
  widgetOnly: widgetOnly,
  unavailable: const Text('页面暂不可用'),
);

class LuaSurface extends ui.LuaSurface {
  const LuaSurface({super.key, required super.id, super.page})
    : super(
        host: const _YuriSurfaceHost(),
        unavailable: const Text('页面暂不可用'),
      );
}
