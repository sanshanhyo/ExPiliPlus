import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:ex_piliplus/services/ojinjinnet_nano_ort.dart';
import 'package:ex_piliplus/services/ojinjinnet_nano_tokenizer.dart';
import 'package:path/path.dart' as path;

/// Tokenization and ONNX inference share one persistent background isolate.
/// Model replacement/unload requests use the same queue as scoring requests.
final class OjinjinNanoNative {
  static Future<_NanoWorker>? _worker;

  static Future<List<double>> scores(
    String directory,
    List<String> texts,
  ) async {
    final worker = await (_worker ??= _startWorker());
    return worker.request(directory, texts);
  }

  static Future<_NanoWorker> _startWorker() {
    late final Future<_NanoWorker> task;
    void reset() {
      if (identical(_worker, task)) _worker = null;
    }

    task = _NanoWorker.start(reset).onError<Object>((error, stack) {
      reset();
      Error.throwWithStackTrace(error, stack);
    });
    return task;
  }

  static Future<void> unload() async {
    final pending = _worker;
    _worker = null;
    if (pending != null) {
      final worker = await pending;
      await worker.request(null, const []);
    }
  }
}

/// Synchronous scorer used only on the inference isolate and by parity tools.
final class OjinjinNanoNativeScorer {
  OjinjinNanoNativeScorer(String directory)
    : _tokenizer = OjinjinNanoTokenizer(
        File(path.join(directory, 'vocab.txt')).readAsStringSync(),
      ),
      _session = OjinjinNanoOrtSession(
        File(path.join(directory, 'model_int8.onnx')),
      );

  final OjinjinNanoTokenizer _tokenizer;
  final OjinjinNanoOrtSession _session;

  List<double> scores(List<String> texts) {
    if (texts.length > 32) throw ArgumentError('Invalid Nano batch size');
    if (texts.isEmpty) return const [];
    final rows = texts.map(_tokenizer.encode).toList(growable: false);
    final buckets = <int, List<int>>{};
    for (var index = 0; index < rows.length; index++) {
      final length = rows[index].length;
      final boundary = length <= 32
          ? 32
          : length <= 64
          ? 64
          : length <= 128
          ? 128
          : 192;
      buckets.putIfAbsent(boundary, () => []).add(index);
    }
    final result = List<double>.filled(texts.length, 0);
    for (final boundary in buckets.keys.toList()..sort()) {
      final indices = buckets[boundary]!;
      final logits = _session.logits(
        [for (final index in indices) rows[index]],
        _tokenizer.padId,
      );
      for (var row = 0; row < indices.length; row++) {
        final scalar = logits[row];
        result[indices[row]] = scalar >= 0
            ? 1 / (1 + math.exp(-scalar))
            : math.exp(scalar) / (1 + math.exp(scalar));
      }
    }
    return result;
  }

  void dispose() => _session.dispose();
}

final class _NanoWorker {
  _NanoWorker(this._onClosed) {
    _responses.listen(_receive);
  }

  final void Function() _onClosed;
  final _responses = ReceivePort();
  final _ready = Completer<SendPort>();
  final _pending = <int, Completer<List<double>>>{};
  var _nextId = 0;
  var _closed = false;
  late final SendPort _commands;

  static Future<_NanoWorker> start(void Function() onClosed) async {
    final worker = _NanoWorker(onClosed);
    try {
      await Isolate.spawn(
        _runWorker,
        worker._responses.sendPort,
        onError: worker._responses.sendPort,
        onExit: worker._responses.sendPort,
        errorsAreFatal: true,
        debugName: 'OjinjinNano',
      );
      worker._commands = await worker._ready.future;
      return worker;
    } catch (_) {
      worker._responses.close();
      rethrow;
    }
  }

  Future<List<double>> request(String? directory, List<String> texts) {
    if (_closed) return Future.error(StateError('Nano worker is closed'));
    final id = _nextId++;
    final completer = _pending[id] = Completer<List<double>>();
    _commands.send((id, directory, texts));
    return completer.future;
  }

  void _receive(dynamic message) {
    if (message is SendPort) {
      _ready.complete(message);
    } else if (message case (
      final int id,
      final List<double>? scores,
      final String? error,
    )) {
      final completer = _pending.remove(id);
      if (completer == null) return;
      if (error != null) {
        completer.completeError(StateError(error));
      } else {
        completer.complete(scores!);
      }
    } else {
      _closed = true;
      final error = StateError('Nano inference worker stopped');
      if (!_ready.isCompleted) _ready.completeError(error);
      for (final completer in _pending.values) {
        completer.completeError(error);
      }
      _pending.clear();
      _responses.close();
      _onClosed();
    }
  }
}

void _runWorker(SendPort responses) {
  final commands = ReceivePort();
  OjinjinNanoNativeScorer? scorer;
  String? loadedDirectory;
  responses.send(commands.sendPort);
  commands.listen((dynamic message) {
    final (id, directory, texts) = message as (int, String?, List<String>);
    try {
      if (directory == null) {
        scorer?.dispose();
        scorer = null;
        loadedDirectory = null;
        responses.send((id, <double>[], null));
        commands.close();
        return;
      }
      if (loadedDirectory != directory || scorer == null) {
        scorer?.dispose();
        scorer = null;
        loadedDirectory = null;
        scorer = OjinjinNanoNativeScorer(directory);
        loadedDirectory = directory;
      }
      responses.send((id, scorer!.scores(texts), null));
    } catch (_) {
      // File paths and full comment text stay inside the worker on failures.
      responses.send((id, null, 'Nano comment scoring failed'));
    }
  });
}
