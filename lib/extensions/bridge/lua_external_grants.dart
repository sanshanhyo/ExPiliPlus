part of 'lua_external.dart';

/// These records are scoped to the current script session. Never serialized
/// into script data, logs, backups or the SDK response.
class LuaServiceBinding {
  LuaServiceBinding._(this.key, this.uri, this._elapsed, int minutes)
    : _until = _elapsed() + minutes * 60000,
      _expires = DateTime.now().add(Duration(minutes: minutes));

  final String key;
  final Uri uri;
  final int Function() _elapsed;
  final int _until;
  final DateTime _expires;
  int _used = 0;

  int get millisecondsLeft {
    final monotonic = (_until - _elapsed()).clamp(0, 3600000);
    final wall = _expires.difference(DateTime.now()).inMilliseconds;
    return wall.clamp(0, monotonic);
  }

  int get secondsLeft => (millisecondsLeft / 1000).ceil();
  int get readsLeft => luaExternalLimits['grantReads']! - _used;
  bool get _alive => secondsLeft > 0 && DateTime.now().isBefore(_expires);
  Map<String, Object> _view() => {
    'key': key,
    'secondsLeft': secondsLeft,
    'readsLeft': readsLeft,
  };
}

class LuaExternalAccess extends ChangeNotifier implements LuaSessionAccess {
  LuaExternalAccess({int Function()? elapsed})
    : _elapsed = elapsed ?? (() => _clock.elapsedMilliseconds);
  final int Function() _elapsed;
  final _services = <String, LuaServiceBinding>{};
  final _history = <String>[];
  final _disabled = <String>{};
  final _recentCalls = <int>[];

  List<String> get history => List.unmodifiable(_history);
  @override
  bool accepts(String topic) => !_disabled.contains(topic);
  void setTopic(String topic, bool enabled) {
    if (enabled) {
      _disabled.remove(topic);
    } else {
      _disabled.add(topic);
    }
    record('${enabled ? '启用' : '暂停'}  $topic');
  }

  @override
  void record(String label) {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    _history.insert(0, '$hh:$mm  $label');
    if (_history.length > luaExternalLimits['auditEntries']!) {
      _history.removeLast();
    }
    notifyListeners();
  }

  @override
  void clear() {
    _services.clear();
    _history.clear();
    _disabled.clear();
    _recentCalls.clear();
    if (hasListeners) notifyListeners();
  }

  bool _acquire() {
    final now = _elapsed();
    _recentCalls.removeWhere((t) => now - t >= 60000);
    if (_recentCalls.length >= luaExternalLimits['scriptPerMinute']!) {
      return false;
    }
    _recentCalls.add(now);
    return true;
  }

  List<LuaServiceBinding> get bindings => [
    for (final resource in _services.values)
      if (resource._alive && resource.readsLeft > 0) resource,
  ];

  LuaServiceBinding _bind(String key, Uri resource, int minutes) {
    if ((minutes != 15 && minutes != luaExternalLimits['grantMaxMinutes']) ||
        parseLuaPublicResource(resource.toString()) == null ||
        !_services.containsKey(key) &&
            _services.length >= luaExternalLimits['serviceSlots']!) {
      throw const FormatException('binding');
    }
    final grant = LuaServiceBinding._(key, resource, _elapsed, minutes);
    _services[key] = grant;
    record('授权  GET  $key  $minutes 分钟');
    return grant;
  }

  bool revoke(String key) {
    if (_services.remove(key) == null) return false;
    record('撤销  $key');
    return true;
  }

  Future<Map<String, Object?>> _read(
    String key,
    LuaInvocation call,
    Future<Object> Function(Uri, LuaInvocation) loader,
  ) async {
    final grant = _services[key];
    if (grant == null || !grant._alive || grant.readsLeft <= 0) {
      return {'bound': false};
    }
    final guarded = LuaInvocation(
      method: call.method,
      args: call.args,
      permissions: call.permissions,
      scriptId: call.scriptId,
      scope: call.scope,
      interactive: call.interactive,
      directory: call.directory,
      library: call.library,
      isActive: () =>
          call.active && identical(_services[key], grant) && grant._alive,
    );
    grant._used++;
    try {
      final data = await loader(grant.uri, guarded);
      _check(guarded);
      record('读取  GET  $key');
      return {'bound': true, 'data': data};
    } catch (_) {
      if (guarded.active) record('失败  GET  $key');
      rethrow;
    } finally {
      if (grant.readsLeft == 0 && identical(_services[key], grant)) {
        _services.remove(key);
      }
    }
  }
}
