import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:synchronized/synchronized.dart';
import 'package:yuri_runtime/contract.dart';
import 'package:yuri_runtime/lua_bindings.dart';
import 'package:yuri_runtime/lua_invocation.dart';
import 'package:yuri_runtime_native/yuri_runtime_native.dart';

part 'kernel.dart';
part 'workshop.dart';

typedef LuaProjection = bool Function(
  Map<String, Object?> ctx,
  String hook,
  Map<String, Object?> data,
  LuaManifest manifest,
);
typedef LuaLibraryProjection = Map<String, Object?> Function(
  Map<String, Object?> data,
  List<String> grants,
);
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

class LuaPlugin<A extends LuaSessionAccess> {
  LuaPlugin._(
    this.source,
    this._manifest,
    LuaPolicy policy,
    this.external,
  ) {
    manifest = LuaManifest.parse(_manifest, policy);
    _private = manifest.permissions.any(policy.isScoped);
    _values = {for (final o in options) o.key: o.value};
  }
  final String source;
  final Map<String, Object?> _manifest;
  String? _workshopDigest;
  String? get workshopDigest => _workshopDigest;
  bool _revoked = false;
  bool get revoked => _revoked;
  _WorkshopBackup? _previous;
  bool get canRollback => _previous != null;
  String? get rollbackVersion => _previous?.version;
  final A external;
  late final LuaManifest manifest;
  late final bool _private;

  String get id => manifest.id;
  String get name => manifest.name;
  String get description => manifest.description;
  String get version => manifest.version;
  List<String> get methods => manifest.methods;
  List<String> get events => manifest.events;
  List<String> get permissions => manifest.permissions;
  List<String> get hooks => manifest.hooks;
  List<String> get contentSources => manifest.contentSources;
  List<String> get contentTypes => manifest.contentTypes;
  List<String> get contentFields => manifest.contentFields;
  List<String> get messageTopics => manifest.messageTopics;
  Map<String, String> get services => manifest.services;
  Map<String, String> get shortcuts => manifest.shortcuts;
  List<LuaOption> get options => manifest.options;
  bool get resident => manifest.resident;
  int get interval => manifest.interval;
  int get storageKiB => manifest.storageKiB;

  _LuaSession _session = _LuaSession();
  void _resetSession() {
    _session.vm?.dispose();
    _session.clearTasks();
    _session = _LuaSession();
  }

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
    'source': source,
    'manifest': _manifest,
    if (_workshopDigest != null) 'workshopDigest': _workshopDigest,
    if (_previous != null) 'previous': _previous!.store(),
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

/// One isolated host and script store. Only caller-provided projections of
/// application data cross into the worker. Await [shutdown] for durable
/// asynchronous cleanup before releasing resources with [disposeEngine].
class LuaEngine<A extends LuaSessionAccess> {
  LuaEngine({
    required this.bindings,
    required this.policy,
    required this.project,
    this.projectLibrary = _emptyLibrary,
    LuaRunner? runner,
  }) : _run = runner ?? LuaRuntime.run;
  final LuaBindings<A> bindings;
  final LuaPolicy policy;
  final LuaProjection project;
  final LuaLibraryProjection projectLibrary;
  static Map<String, Object?> _emptyLibrary(
    Map<String, Object?> _,
    List<String> _,
  ) => const {};

  // Source-free records from older versions hold preferences and progress
  // only. No grant or script can be restored from this archive.
  final _retired = <String, Object?>{};
  final _revokedDigests = <String>{};

  void onStateChanged() {}
  void onRevisionChanged(int value) {}
  int _revision = 0;
  void _advanceRevision() => onRevisionChanged(++_revision);
  final LuaRunner _run;
  final _lock = Lock();
  final _records = <String, LuaPlugin<A>>{};
  final _logs = <String>[];
  final _inFlight = <String, int>{};
  LuaLibraryReader? _reader;
  String? _scope;
  int _epoch = 0;
  bool _closed = false;
  final _timers = <LuaPlugin<A>, Timer>{};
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
      await bindings.clearData(file.parent);
    } finally {
      _store = File('${file.parent.path}/v1.json');
      _retired.clear();
      _revokedDigests.clear();
      _advanceRevision();
      onStateChanged();
    }
  });

  bool _ready = false;
  void ready() {
    if (_ready || _closed) return;
    _ready = true;
    emit('app.ready');
  }

  void emit(String name, [Map<String, Object?> payload = const {}]) =>
      _broadcast(name, payload);

  String operationScope(LuaPlugin<A> s) =>
      _hashScope(jsonEncode([s.id, _scope, s.permissions.toList()..sort()]));

  void _endSession(LuaPlugin<A> script) {
    script.external.clear();
    bindings.forget(operationScope(script));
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

  LuaPlugin<A>? activeScript(String id, String hook) {
    final script = _records[id];
    return script != null && _canCall(script, hook) ? script : null;
  }

  bool hasHook(String hook) => _records.values.any((s) => _canCall(s, hook));
  bool _canCall(LuaPlugin<A> s, String hook) =>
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
    _advanceRevision();
    _schedule();
    onStateChanged();
    if (changed && _store != null) {
      unawaited(flush().catchError((Object _) => _log('无法保存账号授权状态')));
    }
  }

  // The native worker is disposable. Only the host owns clocks. Avoid a
  // backlog on wake, and never overlap two ticks of the same plugin.
  bool _paused = false;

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
      if (_timers.length >= luaRuntimeLimits['maxTimers']!) break;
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
    // Account changes and fired timers can already be persisting without a
    // pending timer. Wait for that writer before the application tears down.
    await _lock.synchronized(() async {
      if (_pendingSave != null && _store != null) await _persist();
    });
  }

  void disposeEngine() {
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
  }

  int get revision => _revision;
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
  List<LuaPlugin<A>> get scripts => List.unmodifiable(_records.values);
  List<LuaPlugin<A>> active(String hook) => [
    for (final s in _records.values)
      if (_canCall(s, hook)) s,
  ];

  void _log(String message) {
    _logs.insert(0, '${DateTime.now().toString().substring(11, 19)}  $message');
    if (_logs.length > 80) _logs.removeLast();
  }

  Future<void> init(String root) async {
    if (_store != null) return;
    final recovery = File('$root/lua/recovery.json');
    final file = _store = recovery.existsSync()
        ? recovery
        : File('$root/lua/v1.json');
    try {
      if (file.existsSync()) {
        if (await file.length() > 12 * 1024 * 1024) {
          throw const FormatException();
        }
        final entries = _map(jsonDecode(await file.readAsString()));
        final previous = entries.remove('@retired');
        if (previous is Map) _retired.addAll(_map(previous));
        final revoked = entries.remove('@revoked');
        if (revoked is List) {
          _revokedDigests.addAll(
            revoked.whereType<String>().where(_digestPattern.hasMatch),
          );
        }
        for (final e in entries.entries) {
          try {
            final data = _map(e.value);
            if (!data.containsKey('source') && !data.containsKey('manifest')) {
              _retired[e.key] = {
                for (final k in ['state', 'values', 'accounts', 'owner'])
                  if (data.containsKey(k)) k: data[k],
              };
              continue;
            }
            if (_records.length >= luaRuntimeLimits['maxScripts']!) continue;
            final s = LuaPlugin<A>._(
              data['source'] as String,
              _map(data['manifest']),
              policy,
              bindings.createAccess(),
            );
            if (s.id != e.key) continue;
            s._restore(data);
            if (data.containsKey('workshopDigest')) {
              final digest = data['workshopDigest'] as String;
              s._workshopDigest = digest;
              s._revoked =
                  _revokedDigests.contains(digest) ||
                  _hashScope(s.source) != digest;
              if (s.revoked) s._enabled = false;
              final old = _WorkshopBackup.restore(data['previous']);
              if (old != null && !_revokedDigests.contains(old.digest)) {
                s._previous = old;
              }
            }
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
    _advanceRevision();
    _schedule();
    onStateChanged();
  }

  Future<void> _persist() async {
    final file = _store!;
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    try {
      final bytes = utf8.encode(
        jsonEncode({
          if (_retired.isNotEmpty) '@retired': _retired,
          if (_revokedDigests.isNotEmpty) '@revoked': _revokedDigests.toList(),
          for (final s in scripts) s.id: s._store(),
        }),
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

  Future<LuaPlugin<A>> inspect(String source) async {
    if (source.length > 65536 ||
        source.trim().isEmpty ||
        utf8.encode(source).length > 65536) {
      throw const FormatException('脚本为空或超过 64 KiB');
    }
    final meta = _map(await _run(source, '', const {}))
      ..removeWhere((key, _) => !luaManifestFields.containsKey(key));
    return LuaPlugin<A>._(source, meta, policy, bindings.createAccess());
  }

  LuaPlugin<A> _get(String id) => _records[id] ?? (throw StateError('脚本不存在'));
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
        _advanceRevision();
        _schedule();
        _log(history);
        onStateChanged();
      });

  Future<void> save(String source, {String? replaceId}) async {
    final script = await inspect(source);
    await _change('已保存  ${script.name}', () {
      final current = replaceId == null ? null : _get(replaceId);
      if (current != null &&
          (current.id != script.id || current.workshopDigest != null)) {
        throw StateError('不能变更脚本 ID 或覆盖工坊脚本');
      }
      _replace(script, current);
    });
  }

  void _replace(LuaPlugin<A> script, LuaPlugin<A>? current) {
    if (current != null) {
      for (final opt in script.options) {
        final v = current._values[opt.key];
        if (opt.accepts(v)) script._values[opt.key] = v!;
      }
      // A script stripped of a permission must not retain the previous
      // account's library snapshot under its new, less privileged identity.
      if (current.permissions
          .where(policy.isScoped)
          .every(script.permissions.contains)) {
        script
          .._state = current._state
          .._owner = current._owner
          .._accounts.addAll(current._accounts);
      }
    } else {
      if (_records.containsKey(script.id)) throw StateError('脚本 ID 已存在');
      if (_records.length >= luaRuntimeLimits['maxScripts']!) {
        throw StateError('脚本数量已达上限');
      }
    }
    if (_scope case final scope?) script._bind(scope);
    _records[script.id] = script;
  }

  /// Verify the catalog before extracting metadata. Updates start disabled
  /// and never inherit the grant of a previous revision.
  Future<void> installWorkshop(
    String source, {
    required String id,
    required String name,
    required String version,
    required String sha256,
    required List<String> permissions,
    String? previousDigest,
  }) async {
    if (!_digestPattern.hasMatch(sha256) ||
        _revokedDigests.contains(sha256) ||
        _hashScope(source) != sha256) {
      throw const FormatException('无法验证脚本文件');
    }
    final script = await inspect(source);
    if (script.id != id ||
        script.name != name ||
        script.version != version ||
        script.permissions.length != permissions.length ||
        !permissions.toSet().containsAll(script.permissions)) {
      throw const FormatException('工坊信息与脚本不符');
    }
    await _change('已安装  ${script.name}', () {
      if (_revokedDigests.contains(sha256)) throw StateError('该版本已撤销');
      final current = _records[id];
      if (current == null
          ? previousDigest != null
          : previousDigest == null ||
                previousDigest != current.workshopDigest ||
                previousDigest == sha256) {
        throw StateError('脚本已变更或 ID 冲突');
      }
      script._workshopDigest = sha256;
      if (current != null && !current.revoked) {
        script._previous = _WorkshopBackup(
          current.source,
          current.version,
          current.workshopDigest!,
        );
      }
      _replace(script, current);
    });
  }

  Future<void> rollbackWorkshop(String id) async {
    final current = _get(id);
    final previous = current._previous;
    if (previous == null || _revokedDigests.contains(previous.digest)) {
      throw StateError('没有可恢复的版本');
    }
    final script = await inspect(previous.source);
    await _change('已恢复  ${script.name}', () {
      if (current != _records[id] ||
          script.id != id ||
          script.version != previous.version ||
          _revokedDigests.contains(previous.digest)) {
        throw StateError('脚本已变更或版本已撤销');
      }
      script._workshopDigest = previous.digest;
      _replace(script, current);
    });
  }

  /// Revocations are cumulative, and take effect in memory even if the
  /// filesystem is temporarily unavailable. Local user scripts are separate.
  Future<void> revokeWorkshop(Iterable<String> digests) =>
      _lock.synchronized(() async {
        final additions = digests.where(_digestPattern.hasMatch).toSet()
          ..removeAll(_revokedDigests);
        if (additions.isEmpty) return;
        _revokedDigests.addAll(additions);
        var changed = false;
        for (final script in _records.values) {
          if (additions.contains(script._previous?.digest)) {
            script._previous = null;
            changed = true;
          }
          if (!additions.contains(script.workshopDigest)) continue;
          script._generation++;
          script
            .._enabled = false
            .._revoked = true;
          _endSession(script);
          changed = true;
        }
        if (changed) {
          _advanceRevision();
          _schedule();
          onStateChanged();
        }
        await _persist();
      });

  Future<void> setEnabled(String id, bool enabled, {bool approved = false}) {
    final s = _get(id);
    final epoch = _epoch;
    return _change('${enabled ? '已启用' : '已停用'}  ${s.name}', () {
      if (s != _get(id)) throw StateError('脚本已更新');
      if (enabled && s.revoked) throw StateError('该版本已撤销');
      if (enabled &&
          s._private &&
          (epoch != _epoch || _scope == null || s._owner != _scope)) {
        throw StateError('账号已切换，请重新授权');
      }
      if (enabled &&
          !s.enabled &&
          s.hooks.contains('timer') &&
          active('timer').length >= luaRuntimeLimits['maxTimers']!) {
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
      _get(id);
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
    LuaPlugin<A> script,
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
        !policy.hookPermissions[hook]!.every(s.permissions.contains)) {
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
      if (hook == 'content' && !luaInputFits(s.source, hook, ctx)) return null;
      if (!s.permissions.contains('data.read') &&
          s.permissions.any(policy.libraryPermissions.containsKey) &&
          policy.userLibraryHooks.contains(hook)) {
        final grants = s.permissions
            .where(policy.libraryPermissions.containsKey)
            .toList();
        final read = _reader;
        if (read == null) return null;
        final library = await read(grants);
        if (!valid()) return null;
        ctx['library'] = projectLibrary(library, grants);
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
      if (policy.stateHooks.contains(hook) &&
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
            onStateChanged();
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
          _advanceRevision();
          try {
            await _persist();
          } catch (_) {
            _log('无法保存脚本状态');
          }
          onStateChanged();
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

  bool _project(
    Map<String, Object?> ctx,
    String hook,
    Map<String, Object?> data,
    LuaPlugin<A> script,
  ) {
    switch (hook) {
      case 'event':
        final name = data['event'];
        final op = policy.events[name];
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
        return true;
      case 'timer':
        ctx['interval'] = script.interval;
        return true;
      default:
        return project(ctx, hook, data, script.manifest);
    }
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
