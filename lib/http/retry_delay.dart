import 'dart:async';

import 'package:dio/dio.dart';

/// Release a pending backoff timer as soon as its request is cancelled.
/// Keep the token callback independent of the request/adapter closures.
Future<void> waitForRetry(Duration delay, CancelToken? token) {
  if (token == null) return Future<void>.delayed(delay);
  if (token.isCancelled) return Future<void>.value();
  final ready = Completer<void>();
  final timer = Timer(delay, ready.complete);
  token.whenCancel.then((_) {
    if (ready.isCompleted) return;
    timer.cancel();
    ready.complete();
  });
  return ready.future;
}
