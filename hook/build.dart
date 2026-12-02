import 'dart:async';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:code_assets/code_assets.dart';
import 'package:crypto/crypto.dart';
import 'package:hooks/hooks.dart';

const _androidRuntime = RuntimeArchive(
  fileName: 'onnxruntime-android-1.22.0.aar',
  url:
      'https://repo.maven.apache.org/maven2/com/microsoft/onnxruntime/'
      'onnxruntime-android/1.22.0/onnxruntime-android-1.22.0.aar',
  sha256: '04a4617a9c797cf49225595e45b5546081cb34c86ac817581141577d3b7dbfe2',
);

const _desktopRuntime = RuntimeArchive(
  fileName: 'microsoft.ml.onnxruntime.1.22.1.nupkg',
  url:
      'https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime/'
      '1.22.1/microsoft.ml.onnxruntime.1.22.1.nupkg',
  sha256: '7b091e012dcfef2f9cc965f2252041101b1840c748ffbc1c18ba047bd6508b1c',
);

// Newer official macOS binaries require macOS 13.3. This release retains the
// application's macOS 12 deployment target and the same stable C API 19.
const _macRuntime = RuntimeArchive(
  fileName: 'microsoft.ml.onnxruntime.1.19.2.nupkg',
  url:
      'https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime/'
      '1.19.2/microsoft.ml.onnxruntime.1.19.2.nupkg',
  sha256: 'fa133c8fe6238445a0dd3e8447baa5c7d16f418caa8e576c7e253ba77b27b61b',
);

Future<void> main(List<String> arguments) async {
  await build(arguments, (input, output) async {
    if (!input.config.buildCodeAssets) {
      return;
    }
    final code = input.config.code;
    // iOS retains its smaller, operator-reduced runtime and native channel.
    if (code.targetOS == OS.iOS) {
      return;
    }
    final target = runtimeTargetFor(code.targetOS, code.targetArchitecture);
    final archiveDirectory = Directory.fromUri(
      input.outputDirectoryShared.resolve('onnxruntime/archives/'),
    )..createSync(recursive: true);
    final archiveFile = await _downloadArchive(
      target.archive,
      archiveDirectory,
    );
    final files = _extractLibraries(
      archiveFile,
      target.libraries,
      input.outputDirectory.resolve('onnxruntime/'),
    );
    output.dependencies.add(archiveFile.uri);
    for (final entry in files.entries) {
      output.assets.code.add(
        CodeAsset(
          package: input.packageName,
          name: entry.key,
          file: entry.value,
          linkMode: DynamicLoadingBundled(),
        ),
      );
    }
  });
}

/// The official, checksum-pinned archive supplying one or more target ABIs.
final class RuntimeArchive {
  const RuntimeArchive({
    required this.fileName,
    required this.url,
    required this.sha256,
  });

  final String fileName;
  final String url;
  final String sha256;
}

/// Archive entries keyed by their native asset names.
final class RuntimeTarget {
  const RuntimeTarget(this.archive, this.libraries);

  final RuntimeArchive archive;
  final Map<String, String> libraries;
}

RuntimeTarget runtimeTargetFor(OS targetOS, Architecture architecture) {
  final String directory;
  if (targetOS == OS.android) {
    directory = switch (architecture) {
      Architecture.arm => 'jni/armeabi-v7a',
      Architecture.arm64 => 'jni/arm64-v8a',
      Architecture.x64 => 'jni/x86_64',
      _ => throw UnsupportedError(
        'Unsupported Android architecture $architecture',
      ),
    };
    return RuntimeTarget(_androidRuntime, {
      'ojinjinnet_onnxruntime': '$directory/libonnxruntime.so',
    });
  }
  if (targetOS == OS.macOS) {
    directory = switch (architecture) {
      Architecture.arm64 => 'runtimes/osx-arm64/native',
      Architecture.x64 => 'runtimes/osx-x64/native',
      _ => throw UnsupportedError(
        'Unsupported macOS architecture $architecture',
      ),
    };
    return RuntimeTarget(_macRuntime, {
      'ojinjinnet_onnxruntime': '$directory/libonnxruntime.dylib',
    });
  }
  if (targetOS == OS.linux && architecture == Architecture.x64) {
    return const RuntimeTarget(_desktopRuntime, {
      'ojinjinnet_onnxruntime': 'runtimes/linux-x64/native/libonnxruntime.so',
      'ojinjinnet_onnxruntime_providers':
          'runtimes/linux-x64/native/libonnxruntime_providers_shared.so',
    });
  }
  if (targetOS == OS.windows && architecture == Architecture.x64) {
    return const RuntimeTarget(_desktopRuntime, {
      'ojinjinnet_onnxruntime': 'runtimes/win-x64/native/onnxruntime.dll',
      'ojinjinnet_onnxruntime_providers':
          'runtimes/win-x64/native/onnxruntime_providers_shared.dll',
    });
  }
  throw UnsupportedError(
    'Nano runtime is unavailable for $targetOS/$architecture',
  );
}

Future<File> _downloadArchive(
  RuntimeArchive archive,
  Directory directory,
) async {
  final destination = File.fromUri(directory.uri.resolve(archive.fileName));
  if (destination.existsSync()) {
    if (await _hasExpectedHash(destination, archive.sha256)) {
      return destination;
    }
    destination.deleteSync();
  }
  for (var attempt = 0; attempt < 3; attempt++) {
    final temporary = File('${destination.path}.$pid.download');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30)
      ..findProxy = HttpClient.findProxyFromEnvironment;
    try {
      stdout.writeln('Downloading ONNX Runtime ${archive.fileName}');
      final request = await client.getUrl(Uri.parse(archive.url));
      final response = await request.close().timeout(
        const Duration(minutes: 1),
      );
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'ONNX Runtime download returned HTTP ${response.statusCode}',
          uri: Uri.parse(archive.url),
        );
      }
      final sink = temporary.openWrite();
      try {
        await sink.addStream(response.timeout(const Duration(minutes: 2)));
      } finally {
        await sink.close();
      }
      if (!await _hasExpectedHash(temporary, archive.sha256)) {
        throw StateError('ONNX Runtime archive checksum mismatch');
      }
      return temporary.renameSync(destination.path);
    } catch (_) {
      if (temporary.existsSync()) {
        temporary.deleteSync();
      }
      if (attempt == 2) {
        rethrow;
      }
      await Future<void>.delayed(Duration(seconds: attempt + 1));
    } finally {
      client.close(force: true);
    }
  }
  throw StateError('ONNX Runtime download did not complete');
}

Future<bool> _hasExpectedHash(File file, String expected) async =>
    (await sha256.bind(file.openRead()).first).toString() == expected;

Map<String, Uri> _extractLibraries(
  File archiveFile,
  Map<String, String> libraries,
  Uri destination,
) {
  Directory.fromUri(destination).createSync(recursive: true);
  final stream = InputFileStream(archiveFile.path);
  try {
    final archive = ZipDecoder().decodeStream(stream);
    final files = <String, Uri>{};
    for (final entry in libraries.entries) {
      final library = archive.findFile(entry.value);
      if (library == null || !library.isFile || library.size == 0) {
        throw StateError('Missing ONNX Runtime library ${entry.value}');
      }
      final file = destination.resolve(entry.value.split('/').last);
      final output = OutputFileStream(file.toFilePath());
      try {
        library.writeContent(output);
      } finally {
        output.closeSync();
      }
      files[entry.key] = file;
    }
    return files;
  } finally {
    stream.closeSync();
  }
}
