part of 'lua_service.dart';

String _hashScope(String text) => sha256.convert(utf8.encode(text)).toString();

/// One session per enabled script and account epoch. The interpreter, open
/// files and Dart function objects are never part of script-visible memory.
final class _LuaSession {
  LuaResident? vm;
  Map<String, Object?> memory = const {};
  final Map<String, Timer> jobs = {};
  final Map<String, Map<String, Object?>> queue = {};
  final Stopwatch tick = Stopwatch()..start();
  int events = 0;
  int requests = 0;
  bool dispatching = false;

  void clearTasks() {
    for (final timer in jobs.values) {
      timer.cancel();
    }
    jobs.clear();
    queue.clear();
  }

  bool take({required bool event}) {
    if (tick.elapsedMilliseconds >= 1000) {
      tick.reset();
      events = requests = 0;
    }
    return event
        ? ++events <= luaKernelLimits['eventsPerSecond']!
        : ++requests <= 64;
  }
}

extension _LuaKernel on LuaService {
  Directory _directoryFor(String id) =>
      Directory('${_store!.parent.path}/apps/${_hashScope(id)}');

  Future<void> _removeData(String id, {String? scope}) async {
    var base = _directoryFor(id);
    if (scope != null) base = Directory('${base.path}/$scope');
    await clearLuaDataDirectory(base);
  }

  void _broadcast(String name, Map<String, Object?> payload) {
    if (_closed || _paused && name != 'app.pause' || _records.isEmpty) return;
    final op = luaEvents[name];
    if (op == null || name == 'task.due' || name == 'message.received') return;
    Map<String, Object?>? projected;
    for (final s in _records.values) {
      if (!_canCall(s, 'event') ||
          !s.events.contains(name) ||
          !op.permissions.every(s.permissions.contains)) {
        continue;
      }
      _enqueue(
        s,
        name,
        projected ??= LuaService._select(payload, op.args.keys),
      );
    }
  }

  bool _enqueue(LuaScript script, String name, Map<String, Object?> payload) {
    final session = script._session;
    if (!session.take(event: true)) return false;
    final key = name == 'task.due' ? 'task.${payload['key']}' : name;
    if (session.queue.length >= 16 && !session.queue.containsKey(key) ||
        name == 'message.received' && session.queue.containsKey(key)) {
      return false;
    }
    session.queue[key] = {'event': name, 'payload': payload};
    if (session.dispatching) return true;
    session.dispatching = true;
    unawaited(
      Future<void>.microtask(() async {
        try {
          while (session.queue.isNotEmpty &&
              !_closed &&
              _records[script.id] == script &&
              identical(script._session, session) &&
              _canCall(script, 'event')) {
            final input = session.queue.remove(session.queue.keys.first)!;
            await call(
              script.id,
              'event',
              input,
              stillCurrent: () => identical(session, script._session),
            );
          }
        } finally {
          session.dispatching = false;
        }
      }),
    );
    return true;
  }

  Map<String, LuaRecipient> _recipients(LuaScript sender, String topic) {
    const event = 'message.received';
    final targets = <String, LuaRecipient>{};
    for (final s in active('event')) {
      if (s == sender ||
          !s.events.contains(event) ||
          !s.messageTopics.contains(topic) ||
          !s.external.accepts(topic) ||
          !s.permissions.contains('message.receive')) {
        continue;
      }
      final generation = s._generation;
      final session = s._session;
      targets[s.id] = (data) {
        if (_paused ||
            _records[s.id] != s ||
            s._generation != generation ||
            s._session != session ||
            !s.external.accepts(topic) ||
            !_canCall(s, 'event')) {
          return false;
        }
        final queued = _enqueue(s, event, {
          'sender': sender.id,
          'topic': topic,
          'data': data,
        });
        if (queued) s.external.record('接收  ${sender.id} / $topic');
        return queued;
      };
    }
    return targets;
  }

  Object _task(LuaScript s, LuaInvocation call) {
    final jobs = s._session.jobs;
    if (call.method == 'task.list') return jobs.keys.toList();
    final key = call.args['key'];
    if (key is! String ||
        !RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]{0,63}$').hasMatch(key)) {
      throw const FormatException();
    }
    if (call.method == 'task.cancel') {
      final existing = jobs.remove(key);
      existing?.cancel();
      final pending = s._session.queue.remove('task.$key');
      return {'cancelled': existing != null || pending != null};
    }
    final seconds = call.args['seconds'];
    final payload = call.args['payload'];
    if (_paused ||
        !s.events.contains('task.due') ||
        seconds is! int ||
        seconds < 1 ||
        seconds > luaLimits['maxInterval']! ||
        payload != null && payload is! Map && payload is! List ||
        utf8.encode(jsonEncode(payload)).length >
            luaKernelLimits['taskPayloadBytes']!) {
      throw const FormatException();
    }
    if (!jobs.containsKey(key) &&
        (jobs.length >= luaKernelLimits['taskCount']! ||
            _records.values.fold<int>(
                  0,
                  (total, script) => total + script._session.jobs.length,
                ) >=
                luaKernelLimits['taskTotal']!)) {
      throw StateError('task quota');
    }
    jobs.remove(key)?.cancel();
    s._session.queue.remove('task.$key');
    jobs[key] = Timer(Duration(seconds: seconds), () {
      jobs.remove(key);
      if (_closed ||
          _paused ||
          !identical(jobs, s._session.jobs) ||
          _records[s.id] != s ||
          !_canCall(s, 'event')) {
        return;
      }
      _enqueue(s, 'task.due', {
        'key': key,
        'payload': ?payload,
      });
    });
    return {'scheduled': true, 'key': key};
  }

  Future<Object?> _dispatch(LuaInvocation call, LuaScript script) async {
    final method = call.method;
    if (!call.active) throw StateError('expired');
    if (method == 'host.capabilities') {
      return {
        'api': 1,
        'version': luaCapabilityVersion,
        'platform': Platform.operatingSystem,
        'methods': luaOperations.keys.toList(),
        'events': luaEvents.keys.toList(),
        'hooks': luaInputs.keys.toList(),
        'objects': luaObjectTypes,
        'nodes': luaUiNodes.keys.toList(),
        'canvas': luaCanvasOps.keys.toList(),
        'permissions': script.permissions,
        'declaredMethods': script.methods,
        'subscriptions': script.events,
        'limits': {...luaLimits, ...luaKernelLimits},
      };
    }
    if (method == 'host.inspect') {
      final name = call.args['name'];
      if (name is! String) throw const FormatException();
      return inspectLuaCapability(name) ?? (throw const FormatException());
    }
    if (luaKernelOperations.containsKey(method)) return _task(script, call);
    if (luaDataOperations.containsKey(method)) return runLuaData(call);
    if (luaMediaOperations.containsKey(method)) return runLuaMedia(call);
    if (luaCommandOperations.containsKey(method)) return runLuaCommand(call);
    if (luaExternalOperations.containsKey(method)) {
      final topic = call.args['topic'] ?? 'default';
      if (method == 'message.share' &&
          (topic is! String || !script.messageTopics.contains(topic))) {
        throw const FormatException();
      }
      return runLuaExternal(
        call,
        access: script.external,
        services: script.services,
        recipients: method == 'message.share'
            ? _recipients(script, topic as String)
            : const {},
      );
    }
    throw const FormatException();
  }

  Future<Object?> _resolve(
    LuaScript script,
    String origin,
    Map<String, Object?> input,
    Object? output,
    bool interactive,
    bool Function() current,
  ) async {
    if (script.methods.isEmpty ||
        output is! Map ||
        !output.containsKey('requests')) {
      return output;
    }
    final scope = operationScope(script);
    final grants = Set<String>.unmodifiable(script.permissions);
    final readOnly = luaReadOnlyHooks.contains(origin);
    int total = 0;
    bool gesture =
        interactive && !_paused && luaInteractiveHooks.contains(origin);
    final start = Stopwatch()..start();
    for (int round = 1; round <= luaKernelLimits['requestRounds']!; round++) {
      if (!current()) return null;
      final envelope = _map(output);
      final requests = validateLuaRequests(
        envelope['requests'],
        methods: script.methods,
      );
      total += requests.length;
      if (total > luaKernelLimits['requestMax']!) {
        throw const FormatException('宿主请求过多');
      }
      final carry = envelope['carry'];
      if (carry != null &&
          (carry is! Map && carry is! List ||
              utf8.encode(jsonEncode(carry)).length >
                  luaKernelLimits['sessionBytes']!)) {
        throw const FormatException('传递数据无效或过大');
      }
      final responses = <Map<String, Object?>>[];
      var bytes = 0;
      for (final request in requests) {
        if (!current()) return null;
        final op = luaOperations[request.method]!;
        final method = request.method;
        final ctx = <String, Object?>{'id': request.id, 'method': method};
        void fail(String code) =>
            responses.add({...ctx, 'ok': false, 'error': code});
        if (!op.permissions.every(grants.contains)) {
          fail('permission');
          continue;
        }
        if (op.interactive &&
            (!gesture ||
                _paused ||
                start.elapsed > const Duration(seconds: 5))) {
          fail('gesture_required');
          continue;
        }
        if (readOnly &&
            !(luaMediaOperations.containsKey(method) ||
                method.startsWith('host.') ||
                method == 'data.analyze')) {
          fail('readonly');
          continue;
        }
        if (!script._session.take(event: false)) {
          fail('busy');
          continue;
        }
        if (op.interactive) gesture = false;
        var running = true;
        bool valid() =>
            running &&
            current() &&
            (!luaExternalOperations.containsKey(method) || !_paused);
        final invocation = LuaInvocation(
          method: method,
          args: request.args,
          permissions: grants,
          scriptId: script.id,
          scope: scope,
          interactive: op.interactive,
          directory: Directory('${_directoryFor(script.id).path}/$scope'),
          library: (names) async {
            if (!valid() ||
                _reader == null ||
                !names.every(grants.contains) ||
                !names.every(luaLibraryPermissions.containsKey)) {
              return {};
            }
            final rows = await _reader!(names);
            return valid() ? LuaService._libraryView(rows, names) : {};
          },
          isActive: valid,
        );
        try {
          final result = await _dispatch(invocation, script).timeout(
            Duration(seconds: op.interactive ? 180 : 8),
          );
          if (!current()) return null;
          final size = utf8.encode(jsonEncode(result)).length;
          if (size > luaKernelLimits['responseBytes']! ||
              size + bytes > luaKernelLimits['responsesBytes']!) {
            fail('oversize');
          } else {
            bytes += size;
            responses.add({
              ...ctx,
              'ok': true,
              'value': ?result,
            });
          }
        } on TimeoutException {
          fail('timeout');
        } on FormatException {
          fail('invalid_args');
        } on Object {
          // Never copy native exceptions with file paths or HTTP details.
          fail('unavailable');
        } finally {
          running = false;
        }
      }
      if (!current()) return null;
      final context = <String, Object?>{
        'time': input['time'],
        'state': input['state'],
        'memory': input['memory'],
        'options': input['options'],
        'origin': origin,
        'input': {
          for (final e in input.entries)
            if (!const {'time', 'state', 'options', 'memory'}.contains(e.key))
              e.key: e.value,
        },
        'round': round,
        'responses': responses,
        'carry': ?carry,
      };
      if (!luaContentFits(script.source, context)) return null;
      output = await _invoke(script, 'result', context);
      if (output is! Map || !output.containsKey('requests')) return output;
    }
    throw const FormatException('请求轮数超限');
  }
}
