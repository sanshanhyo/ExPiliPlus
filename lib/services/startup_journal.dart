import 'dart:convert';
import 'dart:io';

enum StartupMode { normal, recover, blocked }

/// The durable decision for this attempt. The snapshot contains only the
/// startup settings supplied by the caller, with deeply immutable JSON values.
class StartupDecision {
  const StartupDecision._({
    required this.mode,
    required this.attemptId,
    required this.lastKnownGood,
    required this.recoveryStarted,
    required this.stage,
  });

  final StartupMode mode;
  final int attemptId;
  final Map<String, Object?>? lastKnownGood;
  final bool recoveryStarted;
  final String stage;
}

enum _StartupStatus { healthy, normal, recoveryScheduled, recovering, blocked }

/// Persists startup progress separately from the settings being recovered.
///
/// One instance owns a journal in the app process. Calls are serialized and
/// writes replace the previous file atomically on Android. The previous valid
/// record is kept as a backup so a damaged record can still recover its good
/// settings. Callers must finish a write before applying recovery settings.
class StartupJournal {
  StartupJournal(this.file);

  static const _version = 1;
  static const _maxBytes = 256 * 1024;

  final File file;
  Future<void> _pending = Future.value();
  _JournalState? _state;
  bool _begun = false;

  StartupDecision get decision => _requireState().decision;

  /// Two consecutive unfinished foreground starts trigger one safe attempt.
  /// A new build gets a fresh normal attempt while retaining the good snapshot.
  Future<StartupDecision> begin({
    required String buildId,
    String? recoveryRequestId,
  }) => _serialize(() async {
    if (_begun) return decision;
    if (buildId.isEmpty || buildId.length > 256) {
      throw ArgumentError.value(buildId, 'buildId');
    }
    if (recoveryRequestId != null &&
        (recoveryRequestId.isEmpty || recoveryRequestId.length > 128)) {
      throw const FormatException('Invalid native recovery request');
    }
    final loaded = await _load();
    final previous = loaded.state;
    final freshBuild = previous == null || previous.buildId != buildId;
    var status = _StartupStatus.normal;
    var incomplete = 0;
    if (!freshBuild) {
      switch (previous.status) {
        case _StartupStatus.healthy:
          break;
        case _StartupStatus.normal:
          // A backup can predate a successful boot whose primary record was
          // later damaged. Do not count its unfinished marker as another fail.
          incomplete = !loaded.damaged && previous.foreground
              ? previous.incomplete + 1
              : 0;
          if (incomplete >= 2) status = _StartupStatus.recovering;
        case _StartupStatus.recoveryScheduled:
          status = _StartupStatus.recovering;
        case _StartupStatus.recovering:
          status = previous.foreground
              ? _StartupStatus.blocked
              : _StartupStatus.recovering;
        case _StartupStatus.blocked:
          status = _StartupStatus.blocked;
      }
    }
    if (recoveryRequestId != null &&
        recoveryRequestId != previous?.recoveryRequestId) {
      status = _StartupStatus.recovering;
      incomplete = 0;
    }
    final next = _JournalState(
      buildId: buildId,
      attemptId: (previous?.attemptId ?? 0) + 1,
      status: status,
      foreground: true,
      incomplete: incomplete > 2 ? 2 : incomplete,
      stage: _initialStage(status),
      lastKnownGood: previous?.lastKnownGood,
      recoveryRequestId: recoveryRequestId ?? previous?.recoveryRequestId,
    );
    // Preserve the loaded good state in the backup before its replacement.
    _state = previous;
    await _store(next);
    _begun = true;
    return decision;
  });

  /// Records a definite startup failure. Scheduling recovery and actually
  /// starting it are separate so a fresh-process retry gets its first attempt.
  Future<StartupDecision> recordFailure({required int attemptId}) =>
      _serialize(() async {
        final state = _requireState();
        if (state.attemptId != attemptId) return decision;
        final status = switch (state.status) {
          _StartupStatus.normal => _StartupStatus.recoveryScheduled,
          _StartupStatus.recovering => _StartupStatus.blocked,
          _ => null,
        };
        if (status == null) return decision;
        await _store(
          state.copyWith(
            status: status,
            attemptId: state.attemptId + 1,
            stage: _initialStage(status),
          ),
        );
        return decision;
      });

  /// Manual retry is the only way to leave a failed safe attempt on this build.
  Future<StartupDecision> retryRecovery() => _serialize(() async {
    final state = _requireState();
    if (state.status != _StartupStatus.blocked) return decision;
    await _store(
      state.copyWith(
        status: _StartupStatus.recoveryScheduled,
        attemptId: state.attemptId + 1,
        foreground: true,
        stage: 'recoveryScheduled',
      ),
    );
    return decision;
  });

  /// Called only after the actual main or onboarding UI is healthy. A stale
  /// frame callback from a failed attempt cannot replace its recovery snapshot.
  Future<void> markHealthy({
    required int attemptId,
    required Map<String, Object?> startupConfig,
  }) {
    final snapshot = _copySnapshot(startupConfig);
    return _serialize(() async {
      final state = _requireState();
      if (state.attemptId != attemptId || !state.active || !state.foreground) {
        return;
      }
      await _store(
        state.copyWith(
          status: _StartupStatus.healthy,
          incomplete: 0,
          stage: 'ready',
          lastKnownGood: snapshot,
        ),
      );
    });
  }

  /// A known background or cancelled startup is not an unexplained failure.
  /// Returning to the foreground rearms the same unfinished attempt.
  Future<void> setForeground(
    bool foreground, {
    required int attemptId,
  }) => _serialize(() async {
    final state = _requireState();
    if (state.attemptId != attemptId ||
        !state.active ||
        state.foreground == foreground) {
      return;
    }
    await _store(
      state.copyWith(
        foreground: foreground,
        incomplete: foreground ? state.incomplete : 0,
      ),
    );
  });

  Future<void> recordStage(String stage, {required int attemptId}) =>
      _serialize(() async {
        final state = _requireState();
        if (state.attemptId != attemptId || !state.active) return;
        if (stage.isEmpty || stage.length > 128) {
          throw ArgumentError.value(stage, 'stage');
        }
        if (state.stage == stage) return;
        await _store(state.copyWith(stage: stage));
      });

  _JournalState _requireState() {
    final state = _state;
    if (!_begun || state == null) {
      throw StateError('StartupJournal.begin must complete first');
    }
    return state;
  }

  Future<T> _serialize<T>(Future<T> Function() operation) {
    final result = _pending.then((_) => operation());
    // A failed disk write is reported to its caller and does not poison later
    // writes. The in-memory state only advances after the atomic replacement.
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<({bool damaged, _JournalState? state})> _load() async {
    final exists = file.existsSync();
    final primary = exists ? await _read(file) : null;
    if (primary != null) return (damaged: false, state: primary);
    final backup = File('${file.path}.backup');
    final hasBackup = backup.existsSync();
    return (
      damaged: exists || hasBackup,
      state: hasBackup ? await _read(backup) : null,
    );
  }

  Future<_JournalState?> _read(File source) async {
    if (await source.length() > _maxBytes) return null;
    try {
      return _JournalState.fromJson(jsonDecode(await source.readAsString()));
    } on FormatException {
      return null;
    }
  }

  Future<void> _store(_JournalState next) async {
    final encoded = jsonEncode(next.toJson());
    if (utf8.encode(encoded).length > _maxBytes) {
      throw const FormatException('Startup settings snapshot is too large');
    }
    await file.parent.create(recursive: true);
    final previous = _state;
    if (previous != null) {
      final backup = File('${file.path}.backup');
      final backupTemp = File('${backup.path}.tmp');
      await backupTemp.writeAsString(
        jsonEncode(previous.toJson()),
        flush: true,
      );
      await backupTemp.rename(backup.path);
    }
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(encoded, flush: true);
    await temp.rename(file.path);
    _state = next;
  }

  static String _initialStage(_StartupStatus status) => switch (status) {
    _StartupStatus.healthy => 'ready',
    _StartupStatus.normal => 'starting',
    _StartupStatus.recoveryScheduled => 'recoveryScheduled',
    _StartupStatus.recovering => 'restoring',
    _StartupStatus.blocked => 'recoveryFailed',
  };
}

class _JournalState {
  const _JournalState({
    required this.buildId,
    required this.attemptId,
    required this.status,
    required this.foreground,
    required this.incomplete,
    required this.stage,
    required this.lastKnownGood,
    this.recoveryRequestId,
  });

  factory _JournalState.fromJson(Object? value) {
    if (value is! Map ||
        value['version'] != StartupJournal._version ||
        value['buildId'] is! String ||
        (value['buildId'] as String).isEmpty ||
        (value['buildId'] as String).length > 256 ||
        value['attemptId'] is! int ||
        (value['attemptId'] as int) < 1 ||
        value['foreground'] is! bool ||
        value['incomplete'] is! int ||
        (value['incomplete'] as int) < 0 ||
        (value['incomplete'] as int) > 2 ||
        value['stage'] is! String ||
        (value['stage'] as String).length > 128) {
      throw const FormatException('Invalid startup journal');
    }
    final status = _StartupStatus.values.where(
      (status) => status.name == value['status'],
    );
    if (status.isEmpty) {
      throw const FormatException('Invalid startup journal state');
    }
    final requestId = value['recoveryRequestId'];
    if (requestId != null &&
        (requestId is! String || requestId.isEmpty || requestId.length > 128)) {
      throw const FormatException('Invalid native recovery request');
    }
    final snapshot = value['lastKnownGood'];
    if (snapshot != null && snapshot is! Map<String, Object?>) {
      throw const FormatException('Invalid startup settings snapshot');
    }
    return _JournalState(
      buildId: value['buildId'],
      attemptId: value['attemptId'],
      status: status.first,
      foreground: value['foreground'],
      incomplete: value['incomplete'],
      stage: value['stage'],
      lastKnownGood: snapshot == null ? null : _copySnapshot(snapshot),
      recoveryRequestId: requestId,
    );
  }

  final String buildId;
  final int attemptId;
  final _StartupStatus status;
  final bool foreground;
  final int incomplete;
  final String stage;
  final Map<String, Object?>? lastKnownGood;
  final String? recoveryRequestId;

  bool get active =>
      status == _StartupStatus.normal || status == _StartupStatus.recovering;

  StartupDecision get decision => StartupDecision._(
    mode: switch (status) {
      _StartupStatus.healthy || _StartupStatus.normal => StartupMode.normal,
      _StartupStatus.recoveryScheduled ||
      _StartupStatus.recovering => StartupMode.recover,
      _StartupStatus.blocked => StartupMode.blocked,
    },
    attemptId: attemptId,
    lastKnownGood: lastKnownGood,
    recoveryStarted: status == _StartupStatus.recovering,
    stage: stage,
  );

  _JournalState copyWith({
    int? attemptId,
    _StartupStatus? status,
    bool? foreground,
    int? incomplete,
    String? stage,
    Map<String, Object?>? lastKnownGood,
  }) => _JournalState(
    buildId: buildId,
    attemptId: attemptId ?? this.attemptId,
    status: status ?? this.status,
    foreground: foreground ?? this.foreground,
    incomplete: incomplete ?? this.incomplete,
    stage: stage ?? this.stage,
    lastKnownGood: lastKnownGood ?? this.lastKnownGood,
    recoveryRequestId: recoveryRequestId,
  );

  Map<String, Object?> toJson() => {
    'version': StartupJournal._version,
    'buildId': buildId,
    'attemptId': attemptId,
    'status': status.name,
    'foreground': foreground,
    'incomplete': incomplete,
    'stage': stage,
    'lastKnownGood': lastKnownGood,
    if (recoveryRequestId != null) 'recoveryRequestId': recoveryRequestId,
  };
}

Map<String, Object?> _copySnapshot(Map<String, Object?> snapshot) =>
    _copyJson(snapshot, 0) as Map<String, Object?>;

Object? _copyJson(Object? value, int depth) {
  if (depth > 32) {
    throw const FormatException('Startup settings are nested too deeply');
  }
  if (value == null || value is bool || value is String || value is int) {
    return value;
  }
  if (value is double && value.isFinite) return value;
  if (value is List) {
    return List<Object?>.unmodifiable(
      value.map((entry) => _copyJson(entry, depth + 1)),
    );
  }
  if (value is Map && value.keys.every((key) => key is String)) {
    return Map<String, Object?>.unmodifiable({
      for (final entry in value.entries)
        entry.key as String: _copyJson(entry.value, depth + 1),
    });
  }
  throw const FormatException('Startup settings must contain JSON values');
}
