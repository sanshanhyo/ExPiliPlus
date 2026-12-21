part of 'package:ex_piliplus/pages/live_room/controller.dart';

mixin _LiveTraceMixin on GetxController, _LiveDataMixin {
  final _liveTraceTimer = LiveServiceTimer();
  bool _servicesEnabled = true;
  LiveTraceReq? _liveTraceReq;

  Future<void> _initLiveTraceIfNeeded() async {
    if (isClosed || !isLoaded.value || !heartbeat.isLogin) return;
    try {
      // id
      final ruid = this.ruid;
      final roomInfo = roomInfoH5.rawValue?.roomInfo;
      if (ruid == null ||
          roomInfo?.parentAreaId == null ||
          roomInfo?.areaId == null) {
        Utils.reportError('liveTrace: null roomInfo');
        return;
      }
      final parentAreaId = roomInfo!.parentAreaId!;
      final areaId = roomInfo.areaId!;

      // liveBuvid
      final cookies = await heartbeat.cookieJar.loadForRequest(
        Uri.parse(HttpString.baseUrl),
      );
      final liveBuvid = cookies
          .firstWhereOrNull((cookie) => cookie.name == 'LIVE_BUVID')
          ?.value;
      if (isClosed) return;
      if (liveBuvid == null) {
        Utils.reportError('liveTrace: null liveBuvid');
        return;
      }

      _liveTraceReq = LiveTraceReq(
        parentAreaId: parentAreaId,
        areaId: areaId,
        roomId: roomId,
        liveBuvid: liveBuvid,
        ruid: ruid,
      );
      _startLiveTraceTimer();
    } catch (error, stack) {
      if (kDebugMode) Utils.reportError(error, stack);
    }
  }

  void _startLiveTraceTimer() {
    final source = _liveTraceReq;
    if (!_servicesEnabled ||
        source == null ||
        isClosed ||
        _liveTraceTimer.running) {
      return;
    }
    // The HTTP client advances seqId on success. A late response must not
    // mutate the next session's request after pause/resume.
    final request = LiveTraceReq(
      parentAreaId: source.parentAreaId,
      areaId: source.areaId,
      roomId: source.roomId,
      liveBuvid: source.liveBuvid,
      liveUuid: source.liveUuid,
      ruid: source.ruid,
    );
    LiveTraceResp? previous;
    _liveTraceTimer.start(() async {
      try {
        final res = previous == null
            ? await LiveHttp.liveTraceE(traceReq: request, heartbeat: heartbeat)
            : await LiveHttp.liveTraceX(
                traceReq: request,
                traceResp: previous!,
                heartbeat: heartbeat,
              );
        if (res case Success(:final response)) {
          previous = response;
          return Duration(seconds: response.interval);
        }
      } catch (error, stack) {
        if (kDebugMode) Utils.reportError(error, stack);
      }
      return null;
    });
  }

  void _stopLiveTraceTimer() => _liveTraceTimer.stop();
}
