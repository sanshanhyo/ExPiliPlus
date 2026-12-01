import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/services/ojinjinnet_nano_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.response);
  final Future<ResponseBody> Function(RequestOptions, Future<void>?) response;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    calls++;
    return response(options, cancelFuture);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late Directory target;
  late Dio dio;
  late OjinjinNanoModel model;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('nano-download-test-');
    target = Directory('${root.path}/models/${OjinjinNanoModel.directoryName}');
    dio = Dio();
    model = OjinjinNanoModel(
      directoryProvider: () async => target,
      dio: dio,
      supported: true,
      unload: () async {},
    );
  });

  tearDown(() async {
    model.dispose();
    dio.close(force: true);
    await root.delete(recursive: true);
  });

  test('missing or tampered model never becomes available', () async {
    await model.refresh();
    expect(model.isAvailable, isFalse);
    await target.create(recursive: true);
    await File('${target.path}/model_int8.onnx').writeAsBytes(
      Uint8List(OjinjinNanoModel.modelSize),
    );
    await File('${target.path}/vocab.txt').writeAsBytes(
      Uint8List(OjinjinNanoModel.vocabSize),
    );
    await model.refresh(force: true);
    expect(model.isAvailable, isFalse);
  });

  test('unsupported platforms cannot download', () async {
    model.dispose();
    model = OjinjinNanoModel(supported: false, dio: dio);
    final adapter = _Adapter((_, _) async => ResponseBody.fromBytes([], 200));
    dio.httpClientAdapter = adapter;
    await model.download();
    expect(adapter.calls, 0);
    expect(model.error, OjinjinNanoModelError.unsupported);
    expect(model.isAvailable, isFalse);
  });

  test(
    'a truncated archive is rejected and staged files are cleaned',
    () async {
      final adapter = _Adapter((options, _) async {
        expect(options.uri.toString(), OjinjinNanoModel.downloadUrl);
        return ResponseBody.fromBytes([1, 2, 3], 200);
      });
      dio.httpClientAdapter = adapter;
      await model.download();
      expect(model.error, OjinjinNanoModelError.incompleteFile);
      expect(model.isAvailable, isFalse);
      expect(target.existsSync(), isFalse);
      expect(target.parent.listSync(), isEmpty);
    },
  );

  test(
    'a matching-length archive with wrong hash cannot replace files',
    () async {
      await target.create(recursive: true);
      final previous = File('${target.path}/previous-data');
      await previous.writeAsString('retained');
      dio.httpClientAdapter = _Adapter(
        (_, _) async => ResponseBody.fromBytes(
          Uint8List(OjinjinNanoModel.archiveSize),
          200,
        ),
      );
      await model.download();
      expect(model.error, OjinjinNanoModelError.checksumMismatch);
      expect(await previous.readAsString(), 'retained');
      expect(target.parent.listSync(), hasLength(1));
    },
  );

  test(
    'concurrent downloads share one operation and cancellation cleans it',
    () async {
      final started = Completer<void>();
      final adapter = _Adapter((options, cancelFuture) async {
        started.complete();
        await cancelFuture;
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.cancel,
        );
      });
      dio.httpClientAdapter = adapter;
      final first = model.download();
      final second = model.download();
      expect(identical(first, second), isTrue);
      await started.future;
      model.cancelDownload();
      await first;
      expect(adapter.calls, 1);
      expect(model.error, OjinjinNanoModelError.cancelled);
      expect(model.isDownloading, isFalse);
      expect(model.isAvailable, isFalse);
      expect(target.parent.listSync(), isEmpty);
    },
  );
}
