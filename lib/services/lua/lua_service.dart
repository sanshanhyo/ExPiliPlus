import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:synchronized/synchronized.dart';
import 'package:yuri/services/lua/lua_command_contract.dart';
import 'package:yuri/services/lua/lua_commands.dart';
import 'package:yuri/services/lua/lua_contract.dart';
import 'package:yuri/services/lua/lua_data.dart';
import 'package:yuri/services/lua/lua_data_contract.dart';
import 'package:yuri/services/lua/lua_examples.dart';
import 'package:yuri/services/lua/lua_external.dart';
import 'package:yuri/services/lua/lua_external_contract.dart';
import 'package:yuri/services/lua/lua_invocation.dart';
import 'package:yuri/services/lua/lua_media.dart';
import 'package:yuri/services/lua/lua_media_contract.dart';
import 'package:yuri/services/lua/lua_runtime.dart';
import 'package:yuri/services/lua/lua_ui_contract.dart';

export 'package:yuri/services/lua/lua_contract.dart' show LuaOption;

part 'lua_kernel.dart';

typedef LuaLibraryReader = Future<Map<String, Object?>> Function(
  List<String> permissions,
);

typedef LuaRunner = Future<Object?> Function(
  String,
  String,
  Map<String, Object?>,
);

final _control = RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]');
Map<String, Object?> _map(Object? value) {
  if (value is! Map) throw const FormatException('需要 Lua 表');
  return Map<String, Object?>.from(value);
}

class LuaScript {
  LuaScript._(this.source, this._manifest, this.builtIn) {
    final manifest = validateLuaManifest(_manifest);
    id = manifest.id;
    name = manifest.name;
    description = manifest.description;
    version = manifest.version;
    contentSources = manifest.contentSources;
    contentTypes = manifest.contentTypes;
    contentFields = manifest.contentFields;
    methods = manifest.methods;
    events = manifest.events;
    messageTopics = manifest.messageTopics;
    services = manifest.services;
    permissions = manifest.permissions;
    hooks = manifest.hooks;
    options = manifest.options;
    storageKiB = manifest.storageKiB;
    interval = manifest.interval;
    resident = manifest.resident;
    shortcuts = manifest.shortcuts;
    _values = {for (final o in options) o.key: o.value};
  }
  final String source;
  final Map<String, Object?> _manifest;
  final bool builtIn;
  late final String id, name, description, version;
  late final List<String> methods,
      events,
      permissions,
      hooks,
      contentSources,
      contentTypes,
      contentFields;
  late final List<String> messageTopics;
  late final Map<String, String> services;
  final external = LuaExternalAccess();
  late final List<LuaOption> options;
  late final Map<String, String> shortcuts;
  late final bool resident;
  late final int interval, storageKiB;
  _LuaSession _session = _LuaSession();
  void _resetSession() {
    _session.vm?.dispose();
    _session.clearTasks();
    _session = _LuaSession();
  }

  bool get _private =>
      permissions.any(luaContentPrivatePermissions.contains) ||
      permissions.any(luaExternalPermissionLabels.containsKey) ||
      permissions.any(luaExternalExclusive.contains);
  final _accounts = <String, Map<String, Object?>>{};
  String? _owner;
  // Never restore a grant for a different active account.
  void _bind(String scope) {
    if (!_private || _owner == scope) return;
    if (_owner != null && _state.isNotEmpty) _accounts[_owner!] = _state;
    _owner = scope;
    _enabled = false;
    _error = null;
    _state = _accounts.remove(scope) ?? {};
    _generation++;
  }

  late final Map<String, Object> _values;
  Map<String, Object> get values => Map.unmodifiable(_values);
  bool _enabled = false;
  bool get enabled => _enabled;
  bool _legacyPin = false;
  String? _error;
  String? get error => _error;
  Map<String, Object?> _state = {};
  int _generation = 0;
  late final String _stamp = sha256
      .convert(
        utf8.encode(
          jsonEncode([
            source,
            permissions,
            hooks,
            if (resident) 'resident',
            if (methods.isNotEmpty || events.isNotEmpty) ...[methods, events],
            if (services.isNotEmpty) services,
            if (messageTopics.isNotEmpty) messageTopics,
            if (contentSources.isNotEmpty) ...[
              contentSources,
              contentTypes,
              contentFields,
            ],
          ]),
        ),
      )
      .toString();
  Map<String, Object?> _store() => {
    if (!builtIn) ...{'source': source, 'manifest': _manifest},
    if (enabled) 'approval': _stamp,
    if (_legacyPin) 'pinned': true,
    'values': _values,
    'state': _state,
    if (_private && _owner != null) 'owner': _owner,
    if (_private && _accounts.isNotEmpty) 'accounts': _accounts,
  };

  void _restore(Map<String, Object?> data) {
    _enabled = data['approval'] == _stamp;
    _legacyPin = data['pinned'] == true && hooks.contains('widget');
    final values = data['values'];
    if (values is Map) {
      for (final o in options) {
        if (o.accepts(values[o.key])) _values[o.key] = values[o.key] as Object;
      }
    }
    if (_private) {
      _owner = data['owner'] as String?;
      if (_owner == null) _enabled = false;
      if (data['accounts'] is Map) {
        for (final pair in _map(data['accounts']).entries) {
          _accounts[pair.key] = _map(pair.value);
        }
      }
    }
    if (data['state'] is Map) _state = _map(data['state']);
  }
}

/// Grants and private plugin data never travel with settings imports or WebDAV.
/// Only a finite, per-hook view of host data crosses into the worker.
class LuaService extends ChangeNotifier {
  LuaService._(this._run);
  @visibleForTesting
  factory LuaService.forTesting(LuaRunner runner) => LuaService._(runner);
  static final instance = LuaService._(LuaRuntime.run);
  static bool get supported => LuaRuntime.supported;
  final LuaRunner _run;
  final _lock = Lock();
  final _records = <String, LuaScript>{};
  final _logs = <String>[];
  final _inFlight = <String, int>{};
  LuaLibraryReader? _reader;
  String? _scope;
  int _epoch = 0;
  bool _closed = false;
  final _timers = <LuaScript, Timer>{};
  Timer? _pendingSave;
  File? _store;

  Future<void> Function()? onClearBindings;

  Directory? dataDirectory(String scriptId) {
    final script = _records[scriptId];
    if (_closed ||
        _store == null ||
        script == null ||
        !script.enabled ||
        !script.permissions.contains('storage.write') ||
        script._private && (_scope == null || script._owner != _scope)) {
      return null;
    }
    return Directory(
      '${_directoryFor(scriptId).path}/${operationScope(script)}',
    );
  }

  /// Reset also invalidates pending providers. Do not restore old grants or
  /// cached private state when the same script ID is installed later.
  Future<void> clearAll() => _lock.synchronized(() async {
    final file = _store;
    if (file == null) return;
    _epoch++;
    _pendingSave?.cancel();
    _pendingSave = null;
    for (final script in _records.values) {
      _endSession(script);
    }
    _records.clear();
    _logs.clear();
    _schedule();
    await onClearBindings?.call();
    try {
      await clearLuaDataDirectory(file.parent);
    } finally {
      _store = File('${file.parent.path}/v1.json');
      _installDefaults();
      _configuration.value++;
      notifyListeners();
    }
  });

  bool _ready = false;
  void ready() {
    if (_ready || _closed) return;
    _ready = true;
    observeMobileLifecycle();
    emit('app.ready');
  }

  void emit(String name, [Map<String, Object?> payload = const {}]) =>
      _broadcast(name, payload);

  String operationScope(LuaScript s) => _hashScope(
    jsonEncode([
      s.id,
      _scope,
      s.permissions.toList()..sort(),
    ]),
  );

  void _endSession(LuaScript script) {
    script.external.clear();
    if (script.permissions.contains('media.read') ||
        script.permissions.contains('media.pick')) {
      LuaMedia.forget(operationScope(script));
    }
    script._resetSession();
  }

  bool hasContentSource(String source) {
    for (final s in _records.values) {
      if (s.contentSources.contains(source) && _canCall(s, 'content')) {
        return true;
      }
    }
    return false;
  }

  bool hasHook(String hook) => _records.values.any((s) => _canCall(s, hook));
  bool _canCall(LuaScript s, String hook) =>
      !_closed &&
      s.enabled &&
      s.hooks.contains(hook) &&
      (!s._private || _scope != null && s._owner == _scope);

  /// Invalidate old results synchronously, including changes while a read or
  /// state write is in flight. The account key never crosses into the VM.
  void bindLibrary({required String scope, required LuaLibraryReader read}) {
    if (scope.isEmpty) throw ArgumentError('缺少账号作用域');
    _reader = read;
    _epoch++;
    final previous = _scope;
    if (previous != scope) {
      for (final s in _records.values) {
        _endSession(s);
      }
    }
    _scope = scope;
    var changed = false;
    for (final s in _records.values) {
      if (!s._private) continue;
      if (s._owner != scope) {
        s._bind(scope);
        changed = true;
      }
    }
    if (previous != null && previous != scope) {
      _logs.clear();
      emit('account.changed');
    }
    _configuration.value++;
    _schedule();
    notifyListeners();
    if (changed && _store != null) {
      unawaited(flush().catchError((Object _) => _log('无法保存账号授权状态')));
    }
  }

  // The native worker is disposable. Only the host owns clocks. Avoid a
  // backlog on wake, and never overlap two ticks of the same plugin.
  AppLifecycleListener? _lifecycle;
  bool _paused = false;

  void observeMobileLifecycle() {
    _lifecycle ??= AppLifecycleListener(
      onHide: () => setBackgrounded(true),
      onShow: () => setBackgrounded(false),
    );
  }

  /// Timers never catch up after backgrounding. Audio player events remain
  /// independent so controls continue to work during picture-in-picture.
  void setBackgrounded(bool paused) {
    if (_closed || paused == _paused) return;

    _paused = paused;
    if (paused) {
      for (final s in _records.values) {
        s._session.clearTasks();
        s._session.vm?.dispose();
        s._session.vm = null;
      }
    }
    emit(paused ? 'app.pause' : 'app.resume');
    _schedule();
    if (paused && _pendingSave != null) {
      unawaited(flush().catchError((Object _) => _log('无法保存脚本状态')));
    }
  }

  void _schedule() {
    if (_paused || _closed) {
      for (final timer in _timers.values) {
        timer.cancel();
      }
      _timers.clear();
      return;
    }
    for (final s in _timers.keys.toList()) {
      if (!_canCall(s, 'timer') || _records[s.id] != s) {
        _timers.remove(s)!.cancel();
      }
    }
    for (final script in active('timer')) {
      if (_timers.length >= luaLimits['maxTimers']!) break;
      _timers.putIfAbsent(
        script,
        () => Timer.periodic(Duration(seconds: script.interval), (_) {
          if ((_inFlight[script.id] ?? 0) == 0) {
            unawaited(call(script.id, 'timer', const {}));
          }
        }),
      );
    }
  }

  void _queueSave() {
    _pendingSave ??= Timer(const Duration(seconds: 5), () {
      _pendingSave = null;
      unawaited(flush().catchError((Object _) => _log('无法保存脚本状态')));
    });
  }

  Future<void> flush() => _lock.synchronized(() async {
    if (_store != null) await _persist();
  });

  Future<void> shutdown() async {
    if (_closed) return;
    _closed = true;
    for (final s in _records.values) {
      _endSession(s);
    }
    _epoch++;
    _schedule();
    _lifecycle?.dispose();
    _lifecycle = null;
    if (_pendingSave != null) await flush();
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _closed = true;
    for (final s in _records.values) {
      _endSession(s);
    }
    _epoch++;
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    _pendingSave?.cancel();
    _configuration.dispose();
    super.dispose();
  }

  final _configuration = ValueNotifier<int>(0);
  // Do not rebuild each visible video when an unrelated timer saves state.
  ValueListenable<int> get configuration => _configuration;
  int get revision => _configuration.value;
  int get accountEpoch => _epoch;
  // A local action should only refresh the surfaces that belong to its script.
  Object? surfaceToken(String id) {
    final script = _records[id];
    if (script == null || !script.enabled) return null;
    return (
      script,
      script._generation,
      script._state,
      script._session,
      script._session.memory,
    );
  }

  List<String> get logs => List.unmodifiable(_logs);
  List<LuaScript> get scripts => List.unmodifiable(_records.values);
  List<LuaScript> active(String hook) => [
    for (final s in _records.values)
      if (_canCall(s, hook)) s,
  ];

  void _log(String message) {
    _logs.insert(0, '${DateTime.now().toString().substring(11, 19)}  $message');
    if (_logs.length > 80) _logs.removeLast();
  }

  void _installDefaults() {
    for (final example in luaExamples) {
      _records[example.id] = LuaScript._(example.source, example.manifest, true)
        .._enabled = example.permissions.isEmpty;
    }
  }

  Future<void> init(String root) async {
    if (_store != null) return;
    final recovery = File('$root/lua/recovery.json');
    final file = _store = recovery.existsSync()
        ? recovery
        : File('$root/lua/v1.json');
    _installDefaults();
    try {
      if (file.existsSync()) {
        if (await file.length() > 12 * 1024 * 1024) {
          throw const FormatException();
        }
        final entries = _map(jsonDecode(await file.readAsString()));
        for (final e in entries.entries.take(luaLimits['maxScripts']!)) {
          try {
            final data = _map(e.value);
            final s =
                _records[e.key] ??
                LuaScript._(
                  data['source'] as String,
                  _map(data['manifest']),
                  false,
                );
            if (s.id != e.key) continue;
            s._restore(data);
            _records[e.key] = s;
          } catch (_) {
            _log('已跳过无效脚本');
          }
        }
      }
    } catch (_) {
      _log('未能载入脚本配置');
      // Keep the unreadable original available for recovery.
      _store = File('$root/lua/recovery.json');
    }
    _configuration.value++;
    _schedule();
    notifyListeners();
  }

  Future<void> _persist() async {
    final file = _store!;
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    try {
      final bytes = utf8.encode(
        jsonEncode({for (final s in scripts) s.id: s._store()}),
      );
      if (bytes.length > 12 * 1024 * 1024) throw StateError('脚本存储空间已满');
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(file.path);
      _pendingSave?.cancel();
      _pendingSave = null;
    } finally {
      if (temp.existsSync()) await temp.delete();
    }
  }

  Future<LuaScript> inspect(String source) async {
    if (source.length > 65536 ||
        source.trim().isEmpty ||
        utf8.encode(source).length > 65536) {
      throw const FormatException('脚本为空或超过 64 KiB');
    }
    final meta = _map(await _run(source, '', const {}))
      ..removeWhere(
        (key, _) => !luaManifestFields.containsKey(key),
      );
    return LuaScript._(source, meta, false);
  }

  LuaScript _get(String id) => _records[id] ?? (throw StateError('脚本不存在'));
  Future<void> _change(String history, void Function() change) =>
      _lock.synchronized(() async {
        final before = Map.of(_records);
        final oldEpoch = _epoch;
        final snapshot = {
          for (final s in scripts)
            s: (Map.of(s._values), s.enabled, s._error, s._state),
        };
        try {
          change();
          await _persist();
        } catch (_) {
          _records
            ..clear()
            ..addAll(before);
          for (final s in scripts) {
            final old = snapshot[s]!;
            s._values
              ..clear()
              ..addAll(old.$1);
            if (_epoch != oldEpoch && s._private) {
              s._bind(_scope!);
              continue;
            }
            s
              .._enabled = old.$2
              .._error = old.$3
              .._state = old.$4;
          }
          rethrow;
        }
        for (final old in before.values) {
          if (old != _records[old.id] || !old.enabled) _endSession(old);
        }
        _configuration.value++;
        _schedule();
        _log(history);
        notifyListeners();
      });

  Future<void> save(String source, {String? replaceId}) async {
    final script = await inspect(source);
    await _change('已保存  ${script.name}', () {
      if (replaceId != null) {
        final current = _get(replaceId);
        if (current.builtIn || current.id != script.id) {
          throw StateError('不能变更脚本 ID 或覆盖内置脚本');
        }
        for (final opt in script.options) {
          final v = current._values[opt.key];
          if (opt.accepts(v)) script._values[opt.key] = v!;
        }
        // A script stripped of a permission must not retain the previous
        // account's library snapshot under its new, less privileged identity.
        if (current.permissions
            .where(
              (p) =>
                  luaContentPrivatePermissions.contains(p) ||
                  luaExternalPermissionLabels.containsKey(p) ||
                  luaExternalExclusive.contains(p),
            )
            .every(script.permissions.contains)) {
          script
            .._state = current._state
            .._owner = current._owner
            .._accounts.addAll(current._accounts);
        }
      } else {
        if (_records.containsKey(script.id)) throw StateError('脚本 ID 已存在');
        if (_records.length >= luaLimits['maxScripts']!) {
          throw StateError('脚本数量已达上限');
        }
      }
      if (_scope case final scope?) script._bind(scope);
      _records[script.id] = script;
    });
  }

  Future<void> setEnabled(String id, bool enabled, {bool approved = false}) {
    final s = _get(id);
    final epoch = _epoch;
    return _change('${enabled ? '已启用' : '已停用'}  ${s.name}', () {
      if (s != _get(id)) throw StateError('脚本已更新');
      if (enabled &&
          s._private &&
          (epoch != _epoch || _scope == null || s._owner != _scope)) {
        throw StateError('账号已切换，请重新授权');
      }
      if (enabled &&
          !s.enabled &&
          s.hooks.contains('timer') &&
          active('timer').length >= luaLimits['maxTimers']!) {
        throw StateError('最多同时启用 8 个定时脚本');
      }
      if (enabled && !approved && s.permissions.isNotEmpty) {
        throw StateError('需要授权');
      }
      s._generation++;
      s
        .._enabled = enabled
        .._error = null;
    });
  }

  /// Transfer old mobile pins once, before the first layout is displayed.
  /// Inactive plugins retain their slot without being enabled by migration.
  Future<void> migrateHomePins(
    Future<void> Function(List<String> ids) saveLayout,
  ) => _lock.synchronized(() async {
    final pins = scripts.where((s) => s._legacyPin).toList();
    if (pins.isEmpty) return;
    try {
      await saveLayout([for (final script in pins) script.id]);
      for (final script in pins) {
        script._legacyPin = false;
      }
      await _persist();
    } catch (_) {
      // A failed layout write retains the source. On retry the destination
      // deduplicates IDs and does not change the order of existing widgets.
      _log('首页组件迁移未完成');
    }
  });

  Future<void> remove(String id) async {
    await _change('已删除  $id', () {
      if (_get(id).builtIn) throw StateError('内置脚本不能删除');
      _records.remove(id);
    });
    await _removeData(id);
  }

  Future<void> setOption(String id, String key, Object value) => _change(
    '已更新设置  $id',
    () {
      final s = _get(id);
      final option = s.options.where((o) => o.key == key).firstOrNull;
      if (option == null || !option.accepts(value)) throw ArgumentError('无效设置');
      s._generation++;
      s._values[key] = value;
    },
  );

  Future<void> clearState(String id) async {
    final script = _get(id);
    final scope = operationScope(script);
    await _change('已清空数据  $id', () {
      final s = _get(id);
      s._generation++;
      if (script != s || scope != operationScope(s)) {
        throw StateError('脚本或账号已更新');
      }
      s._state = {};
      _endSession(s);
    });
    await _removeData(id, scope: scope);
  }

  Future<Object?> _invoke(
    LuaScript script,
    String hook,
    Map<String, Object?> context,
  ) {
    // Inspection, background callbacks and injected test runners stay cold.
    if (!script.resident || _paused || _run != LuaRuntime.run) {
      return _run(script.source, hook, context);
    }
    final vm = script._session.vm ??= LuaResident(script.source);
    return vm.run(hook, context);
  }

  Future<Object?> call(
    String id,
    String hook,
    Map<String, Object?> data, {
    bool Function()? stillCurrent,
    bool interactive = false,
  }) async {
    final s = _records[id];
    if (s == null ||
        !_canCall(s, hook) ||
        !luaHookPermissions[hook]!.every(s.permissions.contains)) {
      return null;
    }
    final generation = s._generation;
    final epoch = _epoch;
    bool valid() =>
        !_closed &&
        epoch == _epoch &&
        s.enabled &&
        s == _records[id] &&
        generation == s._generation &&
        (stillCurrent?.call() ?? true);
    if (!valid()) return null;
    final count = _inFlight[id] ?? 0;
    if (count >= 4) return null;
    _inFlight[id] = count + 1;
    try {
      final ctx = <String, Object?>{
        'state': s._state,
        if (s.methods.isNotEmpty || s.events.isNotEmpty)
          'memory': s._session.memory,
        'options': s.values,
        'time': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      };
      if (!_project(ctx, hook, data, s)) return null;
      // Public host methods can also be called outside the list pipeline.
      // Never blame (and disable) the script for an oversized host payload.
      if (hook == 'content' && !luaContentFits(s.source, ctx)) return null;
      if (!s.permissions.contains('data.read') &&
          s.permissions.any(luaLibraryPermissions.containsKey) &&
          const {'page', 'widget', 'action'}.contains(hook)) {
        final grants = s.permissions
            .where(luaLibraryPermissions.containsKey)
            .toList();
        final library = await _reader!(grants);
        if (!valid()) return null;
        ctx['library'] = _libraryView(library, grants);
      }
      final original = s._state;
      ctx['state'] = original;
      final memory = s._session.memory;
      final initial = await _invoke(s, hook, ctx);
      if (!valid()) return null;
      final result = s.methods.isEmpty
          ? initial
          : await _resolve(s, hook, ctx, initial, interactive, valid);
      if (!valid()) return null;
      if (const {
            'action',
            'event',
            'button',
            'player',
            'timer',
            'progress',
            'playerMenu',
            'videoMenu',
            'commentMenu',
          }.contains(hook) &&
          result is Map &&
          (result.containsKey('state') ||
              result.containsKey('memory') && ctx.containsKey('memory'))) {
        Map<String, Object?> asMap(String key) {
          final value = result[key];
          return value is List && value.isEmpty ? {} : _map(value);
        }

        final next = result.containsKey('state') ? asMap('state') : original;
        final nextMemory =
            ctx.containsKey('memory') && result.containsKey('memory')
            ? asMap('memory')
            : memory;
        final stateChanged =
            !identical(next, original) &&
            jsonEncode(next) != jsonEncode(original);
        final memoryChanged =
            !identical(nextMemory, memory) &&
            jsonEncode(nextMemory) != jsonEncode(memory);
        if (stateChanged &&
            utf8.encode(jsonEncode(next)).length > s.storageKiB * 1024) {
          throw FormatException('脚本存储超过 ${s.storageKiB} KiB');
        }
        if (memoryChanged &&
            utf8.encode(jsonEncode(nextMemory)).length >
                luaKernelLimits['sessionBytes']!) {
          throw const FormatException('会话数据过大');
        }
        if (stateChanged || memoryChanged) {
          await _lock.synchronized(() async {
            if (!valid() ||
                !identical(s._state, original) ||
                !identical(s._session.memory, memory)) {
              return;
            }
            if (stateChanged) {
              s._state = next;
              if (hook == 'timer' || hook == 'progress' || hook == 'event') {
                _queueSave();
              } else {
                try {
                  await _persist();
                } catch (_) {
                  if (valid()) s._state = original;
                  rethrow;
                }
              }
            }
            if (!valid()) return;
            if (memoryChanged) s._session.memory = nextMemory;
            notifyListeners();
          });
        }
      }
      return valid() ? result : null;
    } catch (e) {
      if (e is LuaRuntimeException &&
          (e.message == '脚本队列已满' ||
              e.message == '脚本排队超时' ||
              e.message == '会话已结束')) {
        // Transient backpressure is not a script failure.
        return null;
      }
      if (valid()) {
        await _lock.synchronized(() async {
          if (!valid()) return;
          s._generation++;
          s._enabled = false;
          _endSession(s);
          _schedule();
          final message = s._private
              ? '脚本运行失败'
              : e.toString().replaceAll(_control, ' ').takeText(240);
          s._error = message;
          _log('${s.name}  $message');
          _configuration.value++;
          try {
            await _persist();
          } catch (_) {
            _log('无法保存脚本状态');
          }
          notifyListeners();
        });
      }
      return null;
    } finally {
      if (_inFlight[id] == 1) {
        _inFlight.remove(id);
      } else {
        _inFlight[id] = (_inFlight[id] ?? 1) - 1;
      }
    }
  }

  static Map<String, Object?> _libraryView(
    Map<String, Object?> library,
    List<String> grants,
  ) {
    final result = <String, Object?>{};
    for (final grant in grants) {
      final name = luaLibraryPermissions[grant]!;
      final rows = library[name];
      final type = switch (name) {
        'history' => 'LuaHistory',
        'favorites' => 'LuaFavorite',
        'following' => 'LuaFollowing',
        _ => throw const FormatException('未知的资料授权'),
      };
      result[name] = [
        if (rows is List)
          for (final row in rows.whereType<Map>().take(20))
            {
              ..._select(
                row,
                luaFields[type]!.keys.where((k) => k != 'videos'),
              ),
              if (name == 'favorites' && row['videos'] is List)
                'videos': [
                  for (final video
                      in (row['videos'] as List).whereType<Map>().take(20))
                    _select(video, luaFields['LuaFavoriteVideo']!.keys),
                ],
            },
      ];
    }
    return result;
  }

  static bool _project(
    Map<String, Object?> ctx,
    String hook,
    Map<String, Object?> data,
    LuaScript script,
  ) {
    switch (hook) {
      case 'event':
        final name = data['event'];
        final op = luaEvents[name];
        if (name is! String ||
            op == null ||
            !script.events.contains(name) ||
            !op.permissions.every(script.permissions.contains)) {
          return false;
        }
        ctx['event'] = name;
        final payload = data['payload'];
        if (payload is! Map) return false;
        if (name == 'message.received') {
          final topic = payload['topic'] ?? 'default';
          if (topic is! String ||
              !script.messageTopics.contains(topic) ||
              !script.external.accepts(topic)) {
            return false;
          }
        }
        ctx['payload'] = name == 'task.due' || name == 'message.received'
            ? payload
            : _select(payload, op.args.keys);
      case 'content':
        return projectLuaContent(
          ctx,
          data,
          sources: script.contentSources,
          types: script.contentTypes,
          fields: script.contentFields,
          permissions: script.permissions,
        );
      case 'player' || 'button' || 'progress' || 'playerMenu':
        ctx.addAll(_select(data, luaPlayerFields.keys));
      case 'filter' || 'card' || 'danmaku' || 'subtitle' || 'comments':
        final (key, type) = switch (hook) {
          'danmaku' => ('items', 'LuaDanmaku'),
          'subtitle' => ('items', 'LuaSubtitle'),
          'comments' => ('comments', 'LuaComment'),
          _ => ('videos', 'LuaVideo'),
        };
        final rows = data[key];
        if (rows is! List || rows.length > 96 || rows.any((e) => e is! Map)) {
          return false;
        }
        ctx[key] = [
          for (final row in rows.cast<Map>())
            _select(row, luaFields[type]!.keys),
        ];
      case 'commentMenu' || 'videoMenu':
        final (key, type) = hook == 'commentMenu'
            ? ('comment', 'LuaComment')
            : ('video', 'LuaVideo');
        final item = data[key];
        if (item is! Map) return false;
        ctx[key] = _select(item, luaFields[type]!.keys);
      case 'action':
        final action = data['action'];
        if (action is! String ||
            action.trim().isEmpty ||
            action.length > 64 ||
            _control.hasMatch(action)) {
          return false;
        }
        ctx['action'] = action.trim();
        final input = data['input'];
        if (input != null) {
          if (!luaInputKinds.contains(input)) return false;
          if (input == 'shortcut' && !script.shortcuts.containsKey(action)) {
            return false;
          }
          ctx['input'] = input;
        }
        final value = data['value'];
        if (value is bool ||
            (value is num && value.isFinite) ||
            (value is String && value.length <= 160)) {
          ctx['value'] = value;
        }
        for (final key in const ['x', 'y']) {
          final coordinate = data[key];
          if (coordinate is num &&
              coordinate.isFinite &&
              coordinate >= 0 &&
              coordinate <= 1) {
            ctx[key] = coordinate;
          }
        }
      case 'timer':
        ctx['interval'] = script.interval;
      case 'page' || 'widget':
        break;
      default:
        return false;
    }
    return true;
  }

  static Map<String, Object?> _select(Map raw, Iterable<String> keys) => {
    for (final k in keys)
      if ((raw[k] is num && (raw[k] as num).isFinite) ||
          raw[k] is bool ||
          raw[k] is String)
        k: raw[k] is String ? (raw[k] as String).takeText(512) : raw[k],
  };
}

extension on String {
  String takeText(int max) =>
      length > max ? String.fromCharCodes(runes.take(max)) : this;
}
