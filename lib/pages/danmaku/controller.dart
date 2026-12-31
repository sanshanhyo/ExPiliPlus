import 'dart:async' show unawaited;
import 'dart:collection';
import 'dart:io' show File;

import 'package:yuri/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:yuri/services/lua/lua_content.dart';
import 'package:yuri/services/lua/lua_media_text.dart';
import 'package:yuri/services/lua/lua_text_resource.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/smart_skip/service.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/plugin/pl_player/controller.dart';
import 'package:yuri/plugin/pl_player/models/data_source.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/path_utils.dart';
import 'package:yuri/utils/utils.dart';
import 'package:yuri/utils/danmaku_utils.dart';
import 'package:path/path.dart' as path;

class PlDanmakuController {
  PlDanmakuController(
    this._cid,
    this._plPlayerController,
    this._isFileSource, {
    this.resource,
  }) : _mergeDanmaku = _plPlayerController.mergeDanmaku;

  final int _cid;
  final Future<LuaTextResource> Function()? resource;
  final PlPlayerController _plPlayerController;
  final bool _mergeDanmaku;
  final bool _isFileSource;

  late final _isLogin = Accounts.main.isLogin;

  final Map<int, List<DanmakuElem>> _dmSegMap = HashMap();
  // 已请求的段落标记
  late final Set<int> _requestedSeg = HashSet();

  bool _disposed = false;
  final _hidden = HashSet<DanmakuElem>.identity();
  int _maskRevision = -1;

  void dispose() {
    _disposed = true;
    _hidden.clear();
    _dmSegMap.clear();
    _requestedSeg.clear();
  }

  Future<void> queryDanmaku(int segmentIndex) async {
    if (_isFileSource || _disposed) {
      return;
    }
    if (_requestedSeg.contains(segmentIndex)) {
      return;
    }
    _requestedSeg.add(segmentIndex);
    final viewer = Accounts.mainRevision.value;
    final res = await SmartSkipService.danmakuSegment(
      cid: _cid,
      segmentIndex: segmentIndex + 1,
    );

    if (_disposed) return;
    if (viewer != Accounts.mainRevision.value) {
      _requestedSeg.remove(segmentIndex);
      return;
    }
    if (res case Success(:final response)) {
      if (response.state == 1) {
        _plPlayerController.dmState.add(_cid);
      }
      final service = LuaService.instance;
      if (LuaService.supported && LuaContent.has('danmaku')) {
        // Decide per original send time before combining equal text. Do not
        // expose the viewer's own or natively blocked messages to scripts.
        final rules = _plPlayerController.filters;
        final eligible = [
          for (final row in response.elems)
            if (!(_isLogin
                    ? row.midHash == _plPlayerController.midHash
                    : row.isSelf) &&
                (rules.count == 0 || !rules.remove(row)))
              row,
        ];
        if (eligible.isNotEmpty) await _filterOnline(eligible, service);
        if (_disposed) return;
        if (viewer != Accounts.mainRevision.value) {
          _requestedSeg.remove(segmentIndex);
          return;
        }
        handleDanmaku(response.elems);
        return;
      }
      final batch = LuaService.supported && service.hasHook('danmaku')
          ? <DanmakuElem>[]
          : null;
      handleDanmaku(response.elems, publicBatch: batch);
      if (batch != null && batch.isNotEmpty) {
        unawaited(_filterOnline(batch, service));
      }
    } else {
      _requestedSeg.remove(segmentIndex);
    }
  }

  // Never block the video player. Legacy masks may arrive after indexing;
  // unified send-time decisions are applied before indexing a segment.
  Future<void> _filterOnline(
    List<DanmakuElem> batch,
    LuaService service,
  ) async {
    final revision = service.revision;
    final account = Accounts.mainRevision.value;
    bool valid() =>
        !_disposed &&
        service.revision == revision &&
        Accounts.mainRevision.value == account;
    final subject = LuaContent.has('danmaku') ? await resource?.call() : null;
    if (subject != null && subject.cid != _cid) return;
    final kept = await LuaMediaText(service).filter(
      batch,
      valid,
      resource: subject ?? LuaTextResource(type: 'video', cid: _cid),
    );
    if (!valid() || identical(kept, batch)) return;
    if (_maskRevision != revision) _hidden.clear();
    _maskRevision = revision;
    final visible = HashSet<DanmakuElem>.identity()..addAll(kept);
    _hidden.addAll(batch.where((item) => !visible.contains(item)));
  }

  void handleDanmaku(
    List<DanmakuElem> elems, {
    List<DanmakuElem>? publicBatch,
  }) {
    if (elems.isEmpty) return;
    final uniques = HashMap<String, DanmakuElem>();

    final filters = _plPlayerController.filters;
    final shouldFilter = filters.count != 0;
    for (final element in elems) {
      if (_isLogin) {
        element.isSelf = element.midHash == _plPlayerController.midHash;
      }

      if (!element.isSelf) {
        if (_mergeDanmaku && !_hidden.contains(element)) {
          final elem = uniques[element.content];
          if (elem == null) {
            uniques[element.content] = element..count = 1;
          } else {
            elem.count++;
            continue;
          }
        }

        if (shouldFilter && filters.remove(element)) {
          continue;
        }
        publicBatch?.add(element);
      }

      final int pos = element.progress ~/ 100; //每0.1秒存储一次
      (_dmSegMap[pos] ??= []).add(element);
    }
  }

  List<DanmakuElem>? getCurrentDanmaku(int progress) {
    if (_isFileSource) {
      initFileDmIfNeeded();
    } else {
      final int segmentIndex = DmUtils.calcSegment(progress);
      if (!_requestedSeg.contains(segmentIndex)) {
        queryDanmaku(segmentIndex);
        return null;
      }
    }
    final chunk = _dmSegMap[progress ~/ 100];
    if (chunk == null || _hidden.isEmpty) return chunk;
    if (_maskRevision != LuaService.instance.revision) {
      _hidden.clear();
      return chunk;
    }
    return chunk.where((item) => !_hidden.contains(item)).toList();
  }

  bool _fileDmLoaded = false;

  void initFileDmIfNeeded() {
    if (_fileDmLoaded) return;
    _fileDmLoaded = true;
    _initFileDm();
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<void> _initFileDm() async {
    try {
      final file = File(
        path.join(
          (_plPlayerController.dataSource as FileSource).dir,
          PathUtils.danmakuName,
        ),
      );
      if (!file.existsSync()) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return;
      final elem = DmSegMobileReply.fromBuffer(bytes).elems;
      handleDanmaku(elem);
    } catch (e, s) {
      Utils.reportError(e, s);
    }
  }
}
