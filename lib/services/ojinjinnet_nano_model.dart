import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:ex_piliplus/services/ojinjinnet_nano.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

enum OjinjinNanoModelError {
  unsupported,
  downloadFailed,
  checksumMismatch,
  cancelled,
  incompleteFile,
  saveFailed,
}

final class _ModelException implements Exception {
  const _ModelException(this.error);
  final OjinjinNanoModelError error;
}

/// Keeps model data outside application assets. Availability requires both
/// pinned payloads, so an interrupted download cannot enable inference.
class OjinjinNanoModel extends ChangeNotifier {
  OjinjinNanoModel({
    Future<Directory> Function()? directoryProvider,
    Dio? dio,
    bool? supported,
    Future<void> Function()? unload,
  }) : _directoryProvider = directoryProvider ?? _defaultDirectory,
       _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 30),
               receiveTimeout: const Duration(minutes: 2),
               followRedirects: true,
               maxRedirects: 8,
               headers: const {'Accept': 'application/octet-stream'},
             ),
           ),
       _supported = supported ?? OjinjinNano.isSupported,
       _unload = unload ?? OjinjinNano.unload {
    _registerLicense();
  }

  static bool _licenseRegistered = false;

  static void _registerLicense() {
    if (_licenseRegistered || Platform.isIOS) return;
    _licenseRegistered = true;
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks([
        'ONNX Runtime',
      ], await rootBundle.loadString('assets/licenses/onnxruntime.txt'));
    });
  }

  static final instance = OjinjinNanoModel();
  static const version = '1.4.0';
  static const directoryName = OjinjinNano.directoryName;
  static const archiveSize = 2103539;
  static const archiveSha256 =
      '59a714d1cbca8c4bcc4c7c8c9334c2c2c9bef40e288da83e73e28f613be0f93b';
  static const downloadUrl =
      'https://github.com/LiJiaHua1024/OjinjinNet/releases/download/v1.4.0/ojinjinnet-nano-int8-v1.4.0.zip';
  static const modelSize = 1279654;
  static const vocabSize = 21380;
  static const modelSha256 =
      '7a40d136af558352492f955b992f34e7618c1e003b259c6b96253d1cda4bd12a';
  static const vocabSha256 =
      '2d6f7e7955612ccba88cbc13b5a20186591c3613cc85667a2cd28be7d4e046ef';

  final Future<Directory> Function() _directoryProvider;
  final Dio _dio;
  final bool _supported;
  final Future<void> Function() _unload;
  bool _available = false;
  bool _checked = false;
  bool _downloading = false;
  double? _progress;
  OjinjinNanoModelError? _error;
  Future<void>? _refreshTask;
  Future<void>? _downloadTask;
  CancelToken? _cancelToken;
  bool _disposed = false;

  bool get isSupported => _supported;
  bool get isAvailable => _supported && _available;
  bool get isDownloading => _downloading;
  double? get progress => _progress;
  OjinjinNanoModelError? get error => _error;

  static Future<Directory> _defaultDirectory() async => Directory(
    path.join(
      (await getApplicationSupportDirectory()).path,
      'models',
      directoryName,
    ),
  );

  Future<void> refresh({bool force = false}) {
    if (_downloadTask != null || (_checked && !force)) {
      return _downloadTask ?? Future.value();
    }
    return _refreshTask ??= _refresh().whenComplete(() => _refreshTask = null);
  }

  Future<void> _refresh() async {
    _available = false;
    _error = null;
    if (_supported) {
      try {
        final directory = await _directoryProvider();
        _available = await compute(_verifyInstalled, directory.path);
      } catch (_) {
        _error = OjinjinNanoModelError.saveFailed;
      }
    }
    _checked = true;
    _notify();
  }

  Future<void> download() {
    return _downloadTask ??= _download().whenComplete(
      () => _downloadTask = null,
    );
  }

  Future<void> _download() async {
    if (!_supported) {
      _error = OjinjinNanoModelError.unsupported;
      _notify();
      return;
    }
    if (_refreshTask != null) await _refreshTask;
    if (!_checked) await _refresh();
    if (_available) return;
    _downloading = true;
    _progress = 0;
    _error = null;
    _notify();
    final token = _cancelToken = CancelToken();
    Directory? staging;
    File? archive;
    Directory? previous;
    var installed = false;
    try {
      final target = await _directoryProvider();
      await target.parent.create(recursive: true);
      staging = await target.parent.createTemp('.$directoryName-install-');
      archive = File(path.join(staging.path, 'download.zip'));
      await _dio.download(
        downloadUrl,
        archive.path,
        cancelToken: token,
        deleteOnError: true,
        onReceiveProgress: (received, total) {
          if (received > archiveSize || total > archiveSize) {
            token.cancel('Invalid model archive size');
            _error = OjinjinNanoModelError.incompleteFile;
            return;
          }
          final fraction = (received / archiveSize).clamp(0.0, 1.0);
          if (_progress == null || fraction - _progress! >= 0.01) {
            _progress = fraction;
            _notify();
          }
        },
      );
      if (token.isCancelled) throw token.cancelError!;
      await compute(_extractModel, {
        'archive': archive.path,
        'directory': staging.path,
      });
      if (token.isCancelled) throw token.cancelError!;
      await archive.delete();
      archive = null;

      if (target.existsSync()) {
        previous = Directory('${staging.path}-previous');
        await target.rename(previous.path);
      }
      try {
        await staging.rename(target.path);
        staging = null;
        installed = true;
      } catch (_) {
        if (previous != null) {
          await previous.rename(target.path);
          previous = null;
        }
        rethrow;
      }
      await _unload();
      _available = true;
      _checked = true;
      _progress = 1;
    } on _ModelException catch (failure) {
      _error = failure.error;
    } on DioException catch (failure) {
      _error ??= CancelToken.isCancel(failure)
          ? OjinjinNanoModelError.cancelled
          : OjinjinNanoModelError.downloadFailed;
    } on FileSystemException {
      _error = OjinjinNanoModelError.saveFailed;
    } catch (_) {
      _error = OjinjinNanoModelError.downloadFailed;
    } finally {
      if (archive != null) await _removeFile(archive);
      if (staging != null) await _removeDirectory(staging);
      if (previous != null && installed) await _removeDirectory(previous);
      _cancelToken = null;
      _downloading = false;
      _notify();
    }
  }

  void cancelDownload() => _cancelToken?.cancel();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    cancelDownload();
    super.dispose();
  }
}

bool _verifyInstalled(String directory) {
  return _matchesFile(
        File(path.join(directory, 'model_int8.onnx')),
        OjinjinNanoModel.modelSize,
        OjinjinNanoModel.modelSha256,
      ) &&
      _matchesFile(
        File(path.join(directory, 'vocab.txt')),
        OjinjinNanoModel.vocabSize,
        OjinjinNanoModel.vocabSha256,
      );
}

bool _matchesFile(File file, int size, String hash) =>
    file.existsSync() &&
    file.lengthSync() == size &&
    sha256.convert(file.readAsBytesSync()).toString() == hash;

void _extractModel(Map<String, String> args) {
  final file = File(args['archive']!);
  if (file.lengthSync() != OjinjinNanoModel.archiveSize) {
    throw const _ModelException(OjinjinNanoModelError.incompleteFile);
  }
  final bytes = file.readAsBytesSync();
  if (sha256.convert(bytes).toString() != OjinjinNanoModel.archiveSha256) {
    throw const _ModelException(OjinjinNanoModelError.checksumMismatch);
  }
  final archive = ZipDecoder().decodeBytes(bytes);
  final names = <String>{};
  var totalSize = 0;
  for (final entry in archive) {
    if (!entry.isFile ||
        !names.add(entry.name) ||
        entry.name.contains('/') ||
        entry.name.contains('\\')) {
      throw const _ModelException(OjinjinNanoModelError.incompleteFile);
    }
    totalSize += entry.size;
    if (totalSize > 3 * 1024 * 1024) {
      throw const _ModelException(OjinjinNanoModelError.incompleteFile);
    }
  }
  for (final name in const ['model_int8.onnx', 'vocab.txt']) {
    final entry = archive.findFile(name);
    if (entry == null) {
      throw const _ModelException(OjinjinNanoModelError.incompleteFile);
    }
    File(path.join(args['directory']!, name)).writeAsBytesSync(entry.content);
  }
  if (!_verifyInstalled(args['directory']!)) {
    throw const _ModelException(OjinjinNanoModelError.checksumMismatch);
  }
}

Future<void> _removeFile(File file) async {
  try {
    if (file.existsSync()) await file.delete();
  } catch (_) {}
}

Future<void> _removeDirectory(Directory directory) async {
  try {
    if (directory.existsSync()) await directory.delete(recursive: true);
  } catch (_) {}
}
