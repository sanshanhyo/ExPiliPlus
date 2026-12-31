part of 'lua_runtime.dart';

/// One immutable script and one authorization/account epoch. The VM is a
/// disposable optimization, not durable storage. The caller owns [dispose].
final class LuaResident {
  LuaResident(this._source);

  final String _source;
  static final _hot = LinkedHashSet<LuaResident>.identity();
  bool _closed = false;
  bool _busy = false;
  Timer? _idle;
  _ResidentWorker? _worker;
  Future<void> _tail = Future.value();
  int _waiting = 0;

  bool get isWarm => _worker != null && !_closed;

  void dispose() {
    _closed = true;
    _evict();
  }

  void _evict() {
    _idle?.cancel();
    _idle = null;
    _hot.remove(this);
    final worker = _worker;
    _worker = null;
    worker?.close();
  }

  /// Serialize callbacks to one VM without occupying global execution slots
  /// while waiting. A revoked owner cannot reopen an evicted worker.
  Future<Object?> run(String handler, Map<String, Object?> input) async {
    if (handler.isEmpty || _closed) throw const LuaRuntimeException('会话已结束');
    if (_waiting >= 4) throw const LuaRuntimeException('脚本队列已满');
    final previous = _tail;
    final done = Completer<void>();
    _tail = done.future;
    _waiting++;
    try {
      await previous;
      if (_closed) throw const LuaRuntimeException('会话已结束');
      return await LuaRuntime._call(_source, handler, input, this);
    } finally {
      _waiting--;
      done.complete();
    }
  }

  Future<Object?> _execute(Uint8List request) async {
    if (_closed) throw const LuaRuntimeException('会话已结束');
    _idle?.cancel();
    _hot.remove(this);
    if (_hot.length >= luaResidentLimit) {
      // Only two global calls can run at once. A three-entry pool therefore
      // always has an idle victim while a new worker is being reserved.
      _hot.firstWhere((entry) => !entry._busy)._evict();
    }
    _busy = true;
    _hot.add(this);
    try {
      final worker = _worker ??= _EmbeddedLua.selected
          ? _ResidentIsolate()
          : _ResidentProcess();
      final result = await worker.invoke(request).timeout(LuaRuntime._deadline);
      if (_closed) throw const LuaRuntimeException('会话已结束');
      return result;
    } on Object catch (error) {
      _evict();
      if (_closed) throw const LuaRuntimeException('会话已结束');
      if (error is LuaRuntimeException) rethrow;
      if (error is TimeoutException) throw const LuaRuntimeException('脚本运行超时');
      throw const LuaRuntimeException('脚本会话不可用');
    } finally {
      _busy = false;
      if (isWarm) {
        _idle = Timer(const Duration(seconds: luaResidentIdleSeconds), _evict);
      }
    }
  }
}

/// The native workers are never multiplexed across different scripts.
abstract interface class _ResidentWorker {
  Future<Object?> invoke(Uint8List request);
  void close();
}

/// A helper can only receive frames on this private pipe. Every frame has a
/// fresh wall-clock and instruction budget inside the child process.
final class _ResidentProcess implements _ResidentWorker {
  Process? _child;
  bool _closed = false;
  late StreamIterator<String> _lines;
  late Future<List<int>> _errors;

  @override
  Future<Object?> invoke(Uint8List request) async {
    if (_child == null) {
      final child = await Process.start(
        LuaRuntime._helper,
        const ['--resident'],
        environment: const {},
        includeParentEnvironment: false,
      );
      if (_closed) {
        child.kill(ProcessSignal.sigkill);
        await Future.wait([
          child.stdout.drain<void>(),
          child.stderr.drain<void>(),
          child.stdin.close(),
        ]);
        throw const LuaRuntimeException('会话已结束');
      }
      _child = child;
      _lines = StreamIterator(
        child.stdout.transform(utf8.decoder).transform(const LineSplitter()),
      );
      // The signed helper itself caps diagnostic bytes and output frame size.
      _errors = child.stderr.expand((chunk) => chunk).take(4096).toList();
    }
    final child = _child!;
    child.stdin
      ..add(request)
      ..add(const [10]);
    await child.stdin.flush();
    if (!await _lines.moveNext()) {
      final exit = await child.exitCode;
      if (exit == -ProcessSignal.sigalrm.signalNumber) {
        throw const LuaRuntimeException('脚本运行超时');
      }
      final error = utf8.decode(await _errors, allowMalformed: true).trim();
      throw LuaRuntimeException(error.isEmpty ? '脚本进程意外退出' : error);
    }
    return jsonDecode(_lines.current);
  }

  @override
  void close() {
    _closed = true;
    final child = _child;
    if (child == null) return;
    child.kill(ProcessSignal.sigkill);
    unawaited(_lines.cancel());
    unawaited(child.stdin.close().then<void>((_) {}, onError: (Object _) {}));
  }
}

/// The VM pointer never leaves its owning worker. Shutdown is ordered after
/// any in-flight bounded native call so it cannot free a live stack.
final class _ResidentIsolate implements _ResidentWorker {
  final _messages = ReceivePort();
  late final StreamIterator<dynamic> _replies = StreamIterator(_messages);
  SendPort? _port;
  bool _closed = false;

  @override
  Future<Object?> invoke(Uint8List request) async {
    if (_port == null) {
      try {
        await Isolate.spawn(
          _serve,
          _messages.sendPort,
          debugName: 'YuriLuaResident',
          onError: _messages.sendPort,
          onExit: _messages.sendPort,
        );
        if (!await _replies.moveNext() || _replies.current is! SendPort) {
          throw const LuaRuntimeException('脚本会话初始化失败');
        }
        _port = _replies.current as SendPort;
        if (_closed) {
          _port!.send(null);
          throw const LuaRuntimeException('会话已结束');
        }
      } on Object {
        _messages.close();
        rethrow;
      }
    }
    _port!.send(request);
    if (await _replies.moveNext()) {
      switch (_replies.current) {
        case (true, final Object? value):
          return value;
        case (false, final String message):
          throw LuaRuntimeException(message);
      }
    }
    throw const LuaRuntimeException('脚本会话已终止');
  }

  @override
  void close() {
    _closed = true;
    // Even if disposal races spawn, finish the handshake and explicitly ask
    // the worker to release its native VM.
    if (_port != null) {
      _port!.send(null);
      _messages.close();
    }
  }

  static Future<void> _serve(SendPort out) async {
    final runtime = _EmbeddedLua._open();
    if (runtime == null) return;
    final requests = ReceivePort();
    Pointer<Void> handle = nullptr;
    try {
      handle = runtime._create(Random.secure().nextInt(1 << 32));
      if (handle == nullptr) return;
      out.send(requests.sendPort);
      await for (final frame in requests.timeout(
        const Duration(seconds: luaResidentIdleSeconds + 15),
        onTimeout: (sink) => sink.close(),
      )) {
        if (frame is! Uint8List) break;
        final result = runtime._invoke(frame, session: handle);
        out.send((true, result));
      }
    } on LuaRuntimeException catch (error) {
      out.send((false, error.message));
    } on FormatException {
      out.send((false, '脚本输出必须是 UTF-8 文本'));
    } finally {
      requests.close();
      if (handle != nullptr) runtime._destroy(handle);
      if (!Platform.isIOS) runtime.library.close();
    }
  }
}
