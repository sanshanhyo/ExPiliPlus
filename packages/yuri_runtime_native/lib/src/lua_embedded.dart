part of 'lua_runtime.dart';

// Request buffers live for one call on the owning worker isolate.
// Keep this private wire format in sync with native/yuri_lua.c.
typedef _LuaRunNative = Int32 Function(
  Pointer<Uint8>,
  Uint32,
  Pointer<Uint8>,
  Uint32,
  Uint32,
);
typedef _LuaRun = int Function(Pointer<Uint8>, int, Pointer<Uint8>, int, int);

final class _EmbeddedLua {
  _EmbeddedLua(this.library);
  final DynamicLibrary library;
  late final _run = library.lookupFunction<_LuaRunNative, _LuaRun>(
    'yuri_lua_run',
  );
  late final _alloc = library
      .lookupFunction<
        Pointer<Uint8> Function(Uint32),
        Pointer<Uint8> Function(int)
      >('yuri_lua_alloc');
  late final _free = library
      .lookupFunction<
        Void Function(Pointer<Uint8>),
        void Function(Pointer<Uint8>)
      >('yuri_lua_free');

  late final _create = library
      .lookupFunction<
        Pointer<Void> Function(Uint32),
        Pointer<Void> Function(int)
      >('yuri_lua_session_create');
  late final _destroy = library
      .lookupFunction<
        Void Function(Pointer<Void>),
        void Function(Pointer<Void>)
      >('yuri_lua_session_destroy');
  late final _sessionRun = library
      .lookupFunction<
        Int32 Function(
          Pointer<Void>,
          Pointer<Uint8>,
          Uint32,
          Pointer<Uint8>,
          Uint32,
        ),
        int Function(Pointer<Void>, Pointer<Uint8>, int, Pointer<Uint8>, int)
      >('yuri_lua_session_run');

  static const _testPath = bool.fromEnvironment('dart.vm.product')
      ? ''
      : String.fromEnvironment('YURI_LUA_TEST_LIBRARY');
  static bool get selected =>
      _testPath.isNotEmpty ||
      Platform.isIOS ||
      Platform.isAndroid ||
      Platform.isWindows;

  static _EmbeddedLua? _open() {
    if (!selected) return null;
    DynamicLibrary? lib;
    try {
      lib = _testPath.isNotEmpty
          ? DynamicLibrary.open(_testPath)
          : Platform.isIOS
          ? DynamicLibrary.process()
          : Platform.isAndroid
          ? DynamicLibrary.open('libyuri_lua.so')
          : DynamicLibrary.open(
              '${File(Platform.resolvedExecutable).parent.path}\\yuri_lua.dll',
            );
      if (supportsLuaBridge(lib.providesSymbol)) {
        final abi = lib.lookupFunction<Uint32 Function(), int Function()>(
          'yuri_lua_abi',
        );
        if (abi() == luaNativeAbi) return _EmbeddedLua(lib);
      }
    } on ArgumentError {
      // A build without the optional native library must still start normally.
    }
    if (!Platform.isIOS) lib?.close();
    return null;
  }

  // Pin the loaded library on the main isolate. Workers close only their own
  // handles, never the iOS process handle.
  static final instance = _open();

  static Future<Object?> execute(Uint8List request) async {
    try {
      return await Isolate.run(
        () => _executeInWorker(request),
        debugName: 'YuriLua',
      );
    } on LuaRuntimeException {
      rethrow;
    } on Object {
      throw const LuaRuntimeException('脚本运行环境不可用');
    }
  }

  static Object? _executeInWorker(Uint8List request) {
    final runtime = _open();
    if (runtime == null) throw const LuaRuntimeException('当前平台未提供 Lua');
    try {
      return runtime._invoke(request);
    } on FormatException {
      throw const LuaRuntimeException('脚本输出必须是 UTF-8 文本');
    } finally {
      if (!Platform.isIOS) runtime.library.close();
    }
  }

  Object? _invoke(Uint8List request, {Pointer<Void>? session}) {
    final envelope = jsonDecode(utf8.decode(request)) as Map<String, dynamic>;
    final writer = _WireWriter()
      ..string(envelope['source'] as String)
      ..string(envelope['handler'] as String)
      ..value(envelope['input'], 0);
    final bytes = writer.buffer.takeBytes();
    if (bytes.length > 768 * 1024) {
      throw const LuaRuntimeException('脚本输入过长');
    }
    const capacity = 256 * 1024;
    final input = _alloc(bytes.length);
    final output = _alloc(capacity);
    try {
      if (input == nullptr || output == nullptr) {
        throw const LuaRuntimeException('脚本内存不足');
      }
      input.asTypedList(bytes.length).setAll(0, bytes);
      final length = session != null
          ? _sessionRun(session, input, bytes.length, output, capacity)
          : _run(
              input,
              bytes.length,
              output,
              capacity,
              Random.secure().nextInt(1 << 32),
            );
      if (length == 0 || length.abs() > capacity) {
        throw const LuaRuntimeException('脚本运行中止');
      }
      if (length < 0) {
        throw LuaRuntimeException(
          utf8.decode(output.asTypedList(-length), allowMalformed: true),
        );
      }
      final reader = _WireReader(output.asTypedList(length));
      final result = reader.value(0);
      if (reader.index != length) throw const LuaRuntimeException('脚本输出格式错误');
      if (utf8.encode(jsonEncode(result)).length > LuaRuntime._outputLimit) {
        throw const LuaRuntimeException('脚本输出过长');
      }
      return result;
    } finally {
      _free(input);
      _free(output);
    }
  }
}

// Tags match yuri_lua.c. Strings are length-prefixed (including object keys)
// and may contain NUL. Scalars are in host byte order.
enum _Tag { none, no, yes, integer, number, string, array, object }

final class _WireWriter {
  final buffer = BytesBuilder(copy: true);
  final _scalar = ByteData(8);
  int _nodes = 0;

  void _length(int n) {
    _scalar.setUint32(0, n, Endian.host);
    buffer.add(_scalar.buffer.asUint8List(0, 4));
  }

  void string(String value) {
    final data = utf8.encode(value);
    _length(data.length);
    buffer.add(data);
  }

  void value(Object? item, int depth) {
    if (depth > 20 || ++_nodes > 8192) {
      throw const LuaRuntimeException('脚本输入层级或项目过多');
    }
    switch (item) {
      case null:
        buffer.addByte(_Tag.none.index);
      case bool b:
        buffer.addByte((b ? _Tag.yes : _Tag.no).index);
      case int n:
        buffer.addByte(_Tag.integer.index);
        _scalar.setInt64(0, n, Endian.host);
        buffer.add(_scalar.buffer.asUint8List());
      case double d:
        buffer.addByte(_Tag.number.index);
        _scalar.setFloat64(0, d, Endian.host);
        buffer.add(_scalar.buffer.asUint8List());
      case String s:
        buffer.addByte(_Tag.string.index);
        string(s);
      case List list:
        buffer.addByte(_Tag.array.index);
        _length(list.length);
        for (final element in list) {
          value(element, depth + 1);
        }
      case Map<String, dynamic> map:
        buffer.addByte(_Tag.object.index);
        _length(map.length);
        for (final entry in map.entries) {
          string(entry.key);
          value(entry.value, depth + 1);
        }
      default:
        throw const LuaRuntimeException('脚本输入格式错误');
    }
  }
}

final class _WireReader {
  _WireReader(this.bytes) : _view = ByteData.sublistView(bytes);
  final Uint8List bytes;
  final ByteData _view;
  int index = 0;
  int _nodes = 0;

  int _advance(int count) {
    final start = index;
    if (count > bytes.length - start) throw const FormatException();
    index += count;
    return start;
  }

  int _length() => _view.getUint32(_advance(4), Endian.host);

  String _string() {
    final length = _length();
    final start = _advance(length);
    return utf8.decode(Uint8List.sublistView(bytes, start, index));
  }

  Object? value(int depth) {
    if (depth > 20 || ++_nodes > 8192) throw const FormatException();
    final tag = bytes[_advance(1)];
    if (tag >= _Tag.values.length) throw const FormatException();
    switch (_Tag.values[tag]) {
      case _Tag.none:
        return null;
      case _Tag.no:
        return false;
      case _Tag.yes:
        return true;
      case _Tag.integer:
        return _view.getInt64(_advance(8), Endian.host);
      case _Tag.number:
        return _view.getFloat64(_advance(8), Endian.host);
      case _Tag.string:
        return _string();
      case _Tag.array:
      case _Tag.object:
        final size = _length();
        if (size > 8192) throw const FormatException();
        if (tag == _Tag.array.index) {
          return [for (int i = 0; i < size; i++) value(depth + 1)];
        }
        return <String, Object?>{
          for (int i = 0; i < size; i++) _string(): value(depth + 1),
        };
    }
  }
}
