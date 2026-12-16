import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

final class _OrtApiBase extends Struct {
  external Pointer<NativeFunction<Pointer<Pointer<Void>> Function(Uint32)>>
  getApi;
  external Pointer<NativeFunction<Pointer<Utf8> Function()>> getVersionString;
}

@Native<Pointer<_OrtApiBase> Function()>(
  symbol: 'OrtGetApiBase',
  assetId: 'package:ex_piliplus/ojinjinnet_onnxruntime',
)
external Pointer<_OrtApiBase> _getApiBase();

typedef _Status = Pointer<Void>;
typedef _Handle = Pointer<Void>;
typedef _OutHandle = Pointer<Pointer<Void>>;

/// The small CPU-only subset of the stable ONNX Runtime C API needed by Nano.
///
/// OrtApi is an append-only table of function pointers. These positions and
/// signatures match Microsoft's onnxruntime_c_api.h, API 19, and are unchanged
/// in the pinned 1.22.x runtime archives. Requesting API 19 makes older or
/// incompatible libraries fail before a function pointer is dereferenced.
final class OjinjinNanoOrtSession {
  OjinjinNanoOrtSession(File model) {
    final base = _getApiBase();
    _api = base.ref.getApi.asFunction<Pointer<Pointer<Void>> Function(int)>()(
      19,
    );
    if (_api == nullptr) {
      throw StateError('ONNX Runtime does not provide C API 19');
    }
    final arena = Arena();
    final environment = arena<Pointer<Void>>();
    final options = arena<Pointer<Void>>();
    final session = arena<Pointer<Void>>();
    try {
      _check(
        _createEnv(
          4,
          'OjinjinNano'.toNativeUtf8(allocator: arena),
          environment,
        ),
      );
      _environment = environment.value;
      _check(_createOptions(options));
      _check(_setOptimization(options.value, 99)); // ORT_ENABLE_ALL
      _check(_setIntraThreads(options.value, 1));
      _check(_setInterThreads(options.value, 1));
      final bytes = model.readAsBytesSync();
      final buffer = arena<Uint8>(bytes.length);
      buffer.asTypedList(bytes.length).setAll(0, bytes);
      _check(
        _createSession(
          _environment,
          buffer.cast(),
          bytes.length,
          options.value,
          session,
        ),
      );
      _session = session.value;
      final allocator = arena<Pointer<Void>>();
      final name = arena<Pointer<Utf8>>();
      _check(_getAllocator(allocator));
      _check(_getOutputName(_session, 0, allocator.value, name));
      try {
        _outputName = name.value.toDartString();
      } finally {
        _check(_allocatorFree(allocator.value, name.value.cast()));
      }
    } catch (_) {
      dispose();
      rethrow;
    } finally {
      if (options.value != nullptr) _releaseOptions(options.value);
      arena.releaseAll();
    }
  }

  late final Pointer<Pointer<Void>> _api;
  _Handle _environment = nullptr;
  _Handle _session = nullptr;
  late final String _outputName;

  Pointer<NativeFunction<T>> _function<T extends Function>(int index) =>
      _api[index].cast<NativeFunction<T>>();

  late final _createEnv =
      _function<_Status Function(Int32, Pointer<Utf8>, _OutHandle)>(3)
          .asFunction<_Status Function(int, Pointer<Utf8>, _OutHandle)>();
  late final _createSession =
      _function<
            _Status Function(_Handle, Pointer<Void>, Size, _Handle, _OutHandle)
          >(8)
          .asFunction<
            _Status Function(_Handle, Pointer<Void>, int, _Handle, _OutHandle)
          >();
  late final _run =
      _function<
            _Status Function(
              _Handle,
              _Handle,
              Pointer<Pointer<Utf8>>,
              Pointer<Pointer<Void>>,
              Size,
              Pointer<Pointer<Utf8>>,
              Size,
              Pointer<Pointer<Void>>,
            )
          >(9)
          .asFunction<
            _Status Function(
              _Handle,
              _Handle,
              Pointer<Pointer<Utf8>>,
              Pointer<Pointer<Void>>,
              int,
              Pointer<Pointer<Utf8>>,
              int,
              Pointer<Pointer<Void>>,
            )
          >();
  late final _createOptions = _function<_Status Function(_OutHandle)>(10)
      .asFunction<_Status Function(_OutHandle)>();
  late final _setOptimization = _function<_Status Function(_Handle, Int32)>(23)
      .asFunction<_Status Function(_Handle, int)>();
  late final _setIntraThreads = _function<_Status Function(_Handle, Int32)>(24)
      .asFunction<_Status Function(_Handle, int)>();
  late final _setInterThreads = _function<_Status Function(_Handle, Int32)>(25)
      .asFunction<_Status Function(_Handle, int)>();
  late final _getOutputName =
      _function<
            _Status Function(_Handle, Size, _Handle, Pointer<Pointer<Utf8>>)
          >(37)
          .asFunction<
            _Status Function(_Handle, int, _Handle, Pointer<Pointer<Utf8>>)
          >();
  late final _createTensor =
      _function<
            _Status Function(
              _Handle,
              Pointer<Void>,
              Size,
              Pointer<Int64>,
              Size,
              Int32,
              _OutHandle,
            )
          >(49)
          .asFunction<
            _Status Function(
              _Handle,
              Pointer<Void>,
              int,
              Pointer<Int64>,
              int,
              int,
              _OutHandle,
            )
          >();
  late final _tensorData = _function<_Status Function(_Handle, _OutHandle)>(51)
      .asFunction<_Status Function(_Handle, _OutHandle)>();
  late final _tensorElementType =
      _function<_Status Function(_Handle, Pointer<Int32>)>(60)
          .asFunction<_Status Function(_Handle, Pointer<Int32>)>();
  late final _tensorElementCount =
      _function<_Status Function(_Handle, Pointer<Size>)>(64)
          .asFunction<_Status Function(_Handle, Pointer<Size>)>();
  late final _tensorShape = _function<_Status Function(_Handle, _OutHandle)>(65)
      .asFunction<_Status Function(_Handle, _OutHandle)>();
  late final _createMemory =
      _function<_Status Function(Int32, Int32, _OutHandle)>(69)
          .asFunction<_Status Function(int, int, _OutHandle)>();
  late final _allocatorFree =
      _function<_Status Function(_Handle, Pointer<Void>)>(76)
          .asFunction<_Status Function(_Handle, Pointer<Void>)>();
  late final _getAllocator = _function<_Status Function(_OutHandle)>(78)
      .asFunction<_Status Function(_OutHandle)>();
  late final _releaseEnvironment = _function<Void Function(_Handle)>(92)
      .asFunction<void Function(_Handle)>();
  late final _releaseStatus = _function<Void Function(_Handle)>(93)
      .asFunction<void Function(_Handle)>();
  late final _releaseMemory = _function<Void Function(_Handle)>(94)
      .asFunction<void Function(_Handle)>();
  late final _releaseSession = _function<Void Function(_Handle)>(95)
      .asFunction<void Function(_Handle)>();
  late final _releaseValue = _function<Void Function(_Handle)>(96)
      .asFunction<void Function(_Handle)>();
  late final _releaseShape = _function<Void Function(_Handle)>(99)
      .asFunction<void Function(_Handle)>();
  late final _releaseOptions = _function<Void Function(_Handle)>(100)
      .asFunction<void Function(_Handle)>();
  late final _errorMessage = _function<Pointer<Utf8> Function(_Handle)>(2)
      .asFunction<Pointer<Utf8> Function(_Handle)>();

  void _check(_Status status) {
    if (status == nullptr) return;
    try {
      throw StateError(
        'Nano inference failed: ${_errorMessage(status).toDartString()}',
      );
    } finally {
      _releaseStatus(status);
    }
  }

  List<double> logits(List<List<int>> tokenRows, int padId) {
    if (_session == nullptr) throw StateError('Nano session is closed');
    if (tokenRows.isEmpty ||
        tokenRows.length > 32 ||
        tokenRows.any((row) => row.length < 2 || row.length > 192)) {
      throw ArgumentError('Invalid Nano token batch');
    }
    final columns = tokenRows
        .map((row) => row.length)
        .reduce(
          (left, right) => left > right ? left : right,
        );
    final count = tokenRows.length * columns;
    final arena = Arena();
    final memory = arena<Pointer<Void>>();
    final idsTensor = arena<Pointer<Void>>();
    final maskTensor = arena<Pointer<Void>>();
    final output = arena<Pointer<Void>>();
    final shapeInfo = arena<Pointer<Void>>();
    try {
      final ids = arena<Int64>(count);
      final mask = arena<Int64>(count);
      ids.asTypedList(count).fillRange(0, count, padId);
      for (var row = 0; row < tokenRows.length; row++) {
        for (var column = 0; column < tokenRows[row].length; column++) {
          final offset = row * columns + column;
          ids[offset] = tokenRows[row][column];
          mask[offset] = 1;
        }
      }
      final shape = arena<Int64>(2);
      shape[0] = tokenRows.length;
      shape[1] = columns;
      _check(
        _createMemory(1, 0, memory),
      ); // OrtArenaAllocator, OrtMemTypeDefault
      _check(
        _createTensor(
          memory.value,
          ids.cast(),
          count * 8,
          shape,
          2,
          7,
          idsTensor,
        ),
      );
      _check(
        _createTensor(
          memory.value,
          mask.cast(),
          count * 8,
          shape,
          2,
          7,
          maskTensor,
        ),
      );
      final names = arena<Pointer<Utf8>>(2);
      names[0] = 'input_ids'.toNativeUtf8(allocator: arena);
      names[1] = 'attention_mask'.toNativeUtf8(allocator: arena);
      final inputs = arena<Pointer<Void>>(2);
      inputs[0] = idsTensor.value;
      inputs[1] = maskTensor.value;
      final outputNames = arena<Pointer<Utf8>>()
        ..value = _outputName.toNativeUtf8(allocator: arena);
      _check(_run(_session, nullptr, names, inputs, 2, outputNames, 1, output));
      _check(_tensorShape(output.value, shapeInfo));
      final type = arena<Int32>();
      final elements = arena<Size>();
      _check(_tensorElementType(shapeInfo.value, type));
      _check(_tensorElementCount(shapeInfo.value, elements));
      if (type.value != 1 || elements.value != tokenRows.length) {
        throw const FormatException('Invalid Nano output shape');
      }
      final data = arena<Pointer<Void>>();
      _check(_tensorData(output.value, data));
      final values = data.value.cast<Float>().asTypedList(tokenRows.length);
      if (values.any((value) => !value.isFinite)) {
        throw const FormatException('Invalid Nano output value');
      }
      return List<double>.of(values, growable: false);
    } finally {
      if (shapeInfo.value != nullptr) _releaseShape(shapeInfo.value);
      if (output.value != nullptr) _releaseValue(output.value);
      if (maskTensor.value != nullptr) _releaseValue(maskTensor.value);
      if (idsTensor.value != nullptr) _releaseValue(idsTensor.value);
      if (memory.value != nullptr) _releaseMemory(memory.value);
      arena.releaseAll();
    }
  }

  void dispose() {
    if (_session != nullptr) _releaseSession(_session);
    if (_environment != nullptr) _releaseEnvironment(_environment);
    _session = nullptr;
    _environment = nullptr;
  }
}
