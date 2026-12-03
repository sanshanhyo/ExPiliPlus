// Run with `dart run lib/scripts/check_android_native_disposer.dart` after pub get.
// Requires a C compiler on macOS or Linux. All generated files use a temporary directory.
import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

// Exercise the patched internal implementation directly.
// ignore: implementation_imports
import 'package:media_kit/src/player/native/core/android_native_disposer.dart';

const _nativeSource = r'''
#define _POSIX_C_SOURCE 200809L
#include <time.h>
#include <stdint.h>
#include <stdatomic.h>
static atomic_int active, maximum, completed, calls[16];
void mpv_terminate_destroy(void* handle) {
  int address = (int)(uintptr_t)handle;
  int count = atomic_fetch_add(&active, 1) + 1;
  int previous = atomic_load(&maximum);
  while (count > previous && !atomic_compare_exchange_weak(&maximum, &previous, count)) {}
  atomic_fetch_add(&calls[address], 1);
  struct timespec delay = {0, 400000000};
  nanosleep(&delay, 0);
  atomic_fetch_add(&completed, 1);
  atomic_fetch_sub(&active, 1);
}
int probe_completed(void) { return atomic_load(&completed); }
int probe_maximum(void) { return atomic_load(&maximum); }
int probe_calls(int address) { return atomic_load(&calls[address]); }
''';

Future<void> main() async {
  if (!Platform.isMacOS && !Platform.isLinux) {
    throw UnsupportedError(
      'This native regression check requires macOS or Linux.',
    );
  }
  final temporary = Directory.systemTemp.createTempSync(
    'android-native-disposer-',
  );
  Timer? ticker;
  try {
    final source = File('${temporary.path}/slow_destroy.c')
      ..writeAsStringSync(_nativeSource);
    final library =
        '${temporary.path}/slow_destroy.${Platform.isMacOS ? 'dylib' : 'so'}';
    final build = await Process.run('cc', [
      '-shared',
      '-fPIC',
      '-std=c11',
      source.path,
      '-o',
      library,
    ]);
    if (build.exitCode != 0) throw StateError(build.stderr.toString());
    final native = DynamicLibrary.open(library);
    final completed = native.lookupFunction<Int32 Function(), int Function()>(
      'probe_completed',
    );
    final maximum = native.lookupFunction<Int32 Function(), int Function()>(
      'probe_maximum',
    );
    final calls = native
        .lookupFunction<Int32 Function(Int32), int Function(int)>(
          'probe_calls',
        );
    final synchronousDestroy = native
        .lookupFunction<
          Void Function(Pointer<Void>),
          void Function(Pointer<Void>)
        >('mpv_terminate_destroy');
    var ticks = 0;
    ticker = Timer.periodic(
      const Duration(milliseconds: 20),
      (_) => ticks += 1,
    );
    synchronousDestroy(Pointer<Void>.fromAddress(7));
    final synchronousTicks = ticks;
    var failureObserved = false;
    try {
      await AndroidNativeDisposer.dispose(
        '${temporary.path}/missing-library',
        15,
      );
    } catch (_) {
      failureObserved = true;
    }
    final jobs = <Future<void>>[];
    var duplicateFuturesShared = true;
    for (var address = 1; address <= 3; address++) {
      final first = AndroidNativeDisposer.dispose(library, address);
      final second = AndroidNativeDisposer.dispose(library, address);
      duplicateFuturesShared &= identical(first, second);
      jobs.addAll([first, second]);
    }
    await Future.wait(jobs).timeout(const Duration(seconds: 10));
    ticker.cancel();
    final perHandle = [
      for (var address = 1; address <= 3; address++) calls(address),
    ];
    final passed =
        failureObserved &&
        duplicateFuturesShared &&
        completed() == 4 &&
        maximum() == 1 &&
        perHandle.every((count) => count == 1) &&
        synchronousTicks == 0 &&
        ticks >= 30;
    stdout.writeln(
      jsonEncode({
        'failureObserved': failureObserved,
        'duplicateFuturesShared': duplicateFuturesShared,
        'completedIncludingSynchronousControl': completed(),
        'maximumConcurrent': maximum(),
        'callsPerHandle': perHandle,
        'ticksDuringSynchronousControl': synchronousTicks,
        'ticksDuringWorkerDisposal': ticks,
        'passed': passed,
      }),
    );
    if (!passed) {
      throw StateError('Android native disposal regression check failed.');
    }
  } finally {
    ticker?.cancel();
    temporary.deleteSync(recursive: true);
  }
}
