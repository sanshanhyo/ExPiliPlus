// This file is part of ExPiliPlus's local media_kit patch.
// Use of this source code is governed by the MIT license in LICENSE.

import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';

import 'package:media_kit/generated/libmpv/bindings.dart';

/// Destroys detached Android players serially without blocking the UI isolate.
abstract class AndroidNativeDisposer {
  static Future<void> _tail = Future<void>.value();
  static final _pending = <(String, int), Future<void>>{};

  /// The caller transfers exclusive ownership of this handle exactly once.
  static Future<void> dispose(String libraryPath, int handleAddress) {
    final request = (libraryPath, handleAddress);
    final pending = _pending[request];
    if (pending != null) return pending;

    // Measure wall-clock time from submission, including time in the queue.
    final warning = Timer(const Duration(seconds: 10), () {
      print(
        'media_kit: Android native teardown is still pending for handle '
        '$handleAddress. The handle remains owned by the disposal queue.',
      );
    });
    final result = _tail.then((_) => _runWorker(request)).whenComplete(() {
      warning.cancel();
      _pending.remove(request);
    });
    _pending[request] = result;
    // Preserve the task's error for its caller while keeping later tasks usable.
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  // Create the isolate closure in a scope containing only its sendable payload.
  static Future<void> _runWorker((String, int) request) {
    return Isolate.run(() {
      final mpv = MPV(DynamicLibrary.open(request.$1));
      mpv.mpv_terminate_destroy(Pointer<mpv_handle>.fromAddress(request.$2));
    });
  }
}
