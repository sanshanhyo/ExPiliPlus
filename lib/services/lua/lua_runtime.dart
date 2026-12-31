import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

final class LuaRuntimeException implements Exception {
  const LuaRuntimeException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Requests contain only JSON values explicitly selected by the host. Each
/// invocation has a new address space, environment and heap. No shell, file
/// names, account handles or script-controlled arguments cross this boundary.
abstract final class LuaRuntime {
  static const _inputLimit = 512 * 1024;
  static const _outputLimit = 128 * 1024;
  static const _maxRunning = 2;
  static const _maxWaiting = 16;
  static const _deadline = Duration(seconds: 2);
  static final _pending = Queue<Completer<void>>();
  static int _running = 0;

  static String get _helper {
    if (!const bool.fromEnvironment('dart.vm.product')) {
      const testHelper = String.fromEnvironment('YURI_LUA_TEST_HELPER');
      if (testHelper.isNotEmpty) return testHelper;
    }
    final contents = File(Platform.resolvedExecutable).parent.parent;
    return '${contents.path}/Helpers/YuriLua';
  }

  static final bool supported = Platform.isMacOS && File(_helper).existsSync();

  static Future<void> _enter() async {
    if (_running < _maxRunning) {
      _running++;
      return;
    }
    if (_pending.length >= _maxWaiting) {
      throw const LuaRuntimeException('脚本队列已满');
    }
    final gate = Completer<void>();
    _pending.addLast(gate);
    await gate.future.timeout(
      _deadline,
      onTimeout: () {
        if (_pending.remove(gate)) {
          throw const LuaRuntimeException('脚本排队超时');
        }
      },
    );
  }

  static void _leave() {
    if (_pending.isEmpty) {
      _running--;
    } else {
      _pending.removeFirst().complete();
    }
  }

  /// An empty handler reads only metadata, omitting top-level functions.
  static Future<Object?> run(
    String source,
    String handler,
    Map<String, Object?> input,
  ) async {
    if (!supported) throw const LuaRuntimeException('当前平台未提供 Lua');
    if (source.length > 65536 ||
        utf8.encode(source).length > 65536 ||
        handler.length > 128) {
      throw const LuaRuntimeException('脚本过长');
    }
    await _enter();
    try {
      final bytes = utf8.encode(
        jsonEncode({'source': source, 'handler': handler, 'input': input}),
      );
      if (bytes.length > _inputLimit) {
        throw const LuaRuntimeException('脚本输入过长');
      }
      return await _execute(bytes);
    } on LuaRuntimeException {
      rethrow;
    } on JsonUnsupportedObjectError {
      throw const LuaRuntimeException('脚本输入格式错误');
    } on FormatException {
      throw const LuaRuntimeException('脚本输出格式错误');
    } on IOException {
      throw const LuaRuntimeException('脚本运行环境不可用');
    } finally {
      _leave();
    }
  }

  static Future<Object?> _execute(Uint8List bytes) async {
    final process = await Process.start(
      _helper,
      const [],
      environment: const {},
      includeParentEnvironment: false,
    );
    var expired = false;
    void terminate() {
      expired = true;
      process.kill(ProcessSignal.sigkill);
    }

    final deadline = Timer(_deadline, terminate);
    Future<Uint8List> drain(Stream<List<int>> stream, int limit) async {
      final buffer = BytesBuilder(copy: false);
      await for (final chunk in stream) {
        if (buffer.length + chunk.length > limit) {
          terminate();
          continue;
        }
        buffer.add(chunk);
      }
      return buffer.takeBytes();
    }

    try {
      final stdout = drain(process.stdout, _outputLimit);
      final stderr = drain(process.stderr, 4096);
      // Drain both pipes while writing, including failures during startup.
      final result = await (
        stdout,
        stderr,
        process.exitCode,
        process.stdin
            .addStream(Stream.value(bytes))
            .whenComplete(
              process.stdin.close,
            ),
      ).wait;
      if (expired || result.$3 == -ProcessSignal.sigalrm.signalNumber) {
        throw const LuaRuntimeException('脚本运行超时');
      }
      if (result.$3 != 0) {
        final error = utf8.decode(result.$2, allowMalformed: true).trim();
        throw LuaRuntimeException(error.isEmpty ? '脚本运行中止' : error);
      }
      return jsonDecode(utf8.decode(result.$1));
    } on ParallelWaitError {
      process.kill(ProcessSignal.sigkill);
      throw const LuaRuntimeException('脚本进程意外退出');
    } finally {
      deadline.cancel();
    }
  }
}
