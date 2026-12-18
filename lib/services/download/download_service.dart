import 'dart:async';
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File;

import 'package:ex_piliplus/grpc/dm.dart';
import 'package:ex_piliplus/http/download.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/sponsor_block.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models/common/sponsor_block/skip_type.dart';
import 'package:ex_piliplus/models/common/video/base_quality.dart';
import 'package:ex_piliplus/models_new/download/bili_download_entry_info.dart';
import 'package:ex_piliplus/models_new/download/bili_download_media_file_info.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/episode.dart' as pgc;
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/result.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/models_new/video/video_detail/data.dart';
import 'package:ex_piliplus/models_new/video/video_detail/episode.dart' as ugc;
import 'package:ex_piliplus/models_new/video/video_detail/page.dart';
import 'package:ex_piliplus/models_new/video/video_play_info/subtitle.dart';
import 'package:ex_piliplus/services/download/download_manager.dart';
import 'package:ex_piliplus/services/smart_skip/download_detector.dart';
import 'package:ex_piliplus/services/smart_skip/fallback.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/cache_manager.dart';
import 'package:ex_piliplus/utils/danmaku_utils.dart';
import 'package:ex_piliplus/utils/extension/file_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/string_ext.dart';
import 'package:ex_piliplus/utils/id_utils.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/subtitle_utils.dart';
import 'package:flutter/foundation.dart'
    show kDebugMode, debugPrint, VoidCallback;

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as path;
import 'package:synchronized/synchronized.dart';

// ref https://github.com/10miaomiao/bilimiao2/blob/master/bilimiao-download/src/main/java/cn/a10miaomiao/bilimiao/download/DownloadService.kt

class DownloadService extends GetxService {
  static const _entryFile = 'entry.json';
  static const _indexFile = 'index.json';
  static const _maxDanmakuConcurrency = 4;

  final _downloadLock = Lock();

  final flagNotifier = SetNotifier();
  final waitDownloadQueue = RxList<BiliDownloadEntryInfo>();
  final downloadList = <BiliDownloadEntryInfo>[];

  int _downloadGeneration = 0;
  Future<void>? _pendingCancellation;
  final _pageDeletions = <String, Future<void>>{};

  bool _isCurrentDownload(int generation, BiliDownloadEntryInfo entry) =>
      generation == _downloadGeneration && identical(curDownload.value, entry);

  int? _curCid;
  int? get curCid => _curCid;
  final curDownload = Rxn<BiliDownloadEntryInfo>();
  void _updateCurStatus(DownloadStatus status) {
    if (curDownload.value != null) {
      curDownload
        ..value!.status = status
        ..refresh();
    }
  }

  DownloadManager? _downloadManager;
  DownloadManager? _audioDownloadManager;

  late Future<void> waitForInitialization;

  var cachePlayInfo = Pref.cachePlayInfo;
  void toggleCachePlayInfo() {
    cachePlayInfo = !cachePlayInfo;
    GStorage.setting.put(SettingBoxKey.cachePlayInfo, cachePlayInfo);
  }

  @override
  void onInit() {
    super.onInit();
    initDownloadList();
  }

  int _listGeneration = 0;

  void initDownloadList() {
    final generation = ++_listGeneration;
    waitForInitialization = _readDownloadList(generation, downloadPath);
  }

  bool _belongsToRoot(BiliDownloadEntryInfo entry, String root) =>
      path.isWithin(path.normalize(root), path.normalize(entry.entryDirPath));

  Future<void> _readDownloadList(int generation, String root) async {
    // A deletion may finish while this scan is awaiting file I/O. Remember its
    // paths so rows read before removal cannot be published afterward.
    final deletingPages = _pageDeletions.keys.toSet();
    bool isVisible(BiliDownloadEntryInfo entry) => !deletingPages.contains(
      path.normalize(path.absolute(entry.pageDirPath)),
    );
    final previousCompleted = downloadList.map((e) => e.entryDirPath).toSet();
    final completed = <BiliDownloadEntryInfo>[];
    final pending = <BiliDownloadEntryInfo>[];
    final previousPending = waitDownloadQueue
        .map((e) => e.entryDirPath)
        .toSet();
    final downloadDir = Directory(root);
    if (!downloadDir.existsSync()) await downloadDir.create(recursive: true);
    await for (final dir in downloadDir.list()) {
      if (dir is Directory &&
          !deletingPages.contains(path.normalize(path.absolute(dir.path)))) {
        completed.addAll(await _readDownloadDirectory(dir, pending));
      }
      if (generation != _listGeneration) return;
    }
    if (generation != _listGeneration || root != downloadPath) return;

    final currentPending = waitDownloadQueue
        .where((entry) => _belongsToRoot(entry, root) && isVisible(entry))
        .toList();
    final currentCompleted = downloadList
        .where((entry) => _belongsToRoot(entry, root) && isVisible(entry))
        .toList();
    final removed = previousPending.difference({
      ...currentPending.map((entry) => entry.entryDirPath),
      ...currentCompleted.map((entry) => entry.entryDirPath),
    });
    final scannedCompletedPaths = completed.map((e) => e.entryDirPath).toSet();
    final completedByPath = {
      for (final entry in completed)
        if (isVisible(entry) && !removed.contains(entry.entryDirPath))
          entry.entryDirPath: entry,
      for (final entry in currentCompleted)
        if (scannedCompletedPaths.contains(entry.entryDirPath) ||
            !previousCompleted.contains(entry.entryDirPath))
          entry.entryDirPath: entry,
    };
    final pendingByPath = {
      for (final entry in pending)
        if (isVisible(entry) && !removed.contains(entry.entryDirPath))
          entry.entryDirPath: entry,
      for (final entry in currentPending) entry.entryDirPath: entry,
    }..removeWhere((key, value) => completedByPath.containsKey(key));
    // An in-flight download retains its owner even if the library directory
    // changes. All other pending entries belong to the selected directory.
    if (curDownload.value case final active?) {
      if (isVisible(active)) pendingByPath[active.entryDirPath] = active;
    }
    downloadList
      ..clear()
      ..addAll(completedByPath.values)
      ..sort((a, b) => b.timeUpdateStamp.compareTo(a.timeUpdateStamp));
    waitDownloadQueue.assignAll(pendingByPath.values);
    flagNotifier.refresh();
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<List<BiliDownloadEntryInfo>> _readDownloadDirectory(
    Directory pageDir,
    List<BiliDownloadEntryInfo> pending,
  ) async {
    final result = <BiliDownloadEntryInfo>[];

    if (!pageDir.existsSync()) {
      return result;
    }

    await for (final entryDir in pageDir.list()) {
      if (entryDir is Directory) {
        final entryDirPath = entryDir.path;
        final entryFile = File(path.join(entryDirPath, _entryFile));
        if (entryFile.existsSync()) {
          try {
            final entryJson = await entryFile.readAsString();
            final entry =
                BiliDownloadEntryInfo.fromJson(
                    jsonDecode(entryJson),
                    entryDirPath,
                  )
                  ..pageDirPath = pageDir.path
                  ..entryDirPath = entryDirPath;
            if (entry.isCompleted) {
              result.add(entry);
            } else {
              pending.add(entry..status = DownloadStatus.wait);
            }
          } catch (_) {
            if (kDebugMode) rethrow;
          }
        }
      }
    }

    return result;
  }

  void downloadVideo({
    required Part page,
    VideoDetailData? videoDetail,
    ugc.EpisodeItem? videoArc,
    required VideoQuality videoQuality,
    AudioQuality? audioQuality,
    SeasonInfo? seasonInfo,
  }) {
    final cid = page.cid!;
    if (downloadList.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    if (waitDownloadQueue.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    final pageData = PageInfo(
      cid: cid,
      page: page.page!,
      from: page.from,
      part: page.part,
      vid: page.vid,
      hasAlias: false,
      tid: 0,
      width: 0,
      height: 0,
      rotate: 0,
      downloadTitle: Get.context?.l10n.downloadVideoCachedNotification ?? '',
      downloadSubtitle: videoDetail?.title ?? videoArc!.title,
    );
    final currentTime = DateTime.now().millisecondsSinceEpoch;
    final entry = BiliDownloadEntryInfo(
      mediaType: 2,
      hasDashAudio: false,
      isCompleted: false,
      totalBytes: 0,
      downloadedBytes: 0,
      title: videoDetail?.title ?? videoArc!.title!,
      description: videoDetail?.desc ?? '',
      typeTag: videoQuality.code.toString(),
      cover: (videoDetail?.pic ?? videoArc!.cover!).http2https,
      preferedVideoQuality: videoQuality.code,
      preferedAudioQuality: audioQuality?.code,
      qualityPithyDescription: videoQuality.desc,
      guessedTotalBytes: 0,
      totalTimeMilli: (page.duration ?? 0) * 1000,
      danmakuCount:
          videoDetail?.stat?.danmaku ?? videoArc?.arc?.stat?.danmaku ?? 0,
      timeUpdateStamp: currentTime,
      timeCreateStamp: currentTime,
      canPlayInAdvance: true,
      interruptTransformTempFile: false,
      avid: videoDetail?.aid ?? videoArc!.aid!,
      spid: 0,
      seasonId: null,
      ep: null,
      source: null,
      bvid: videoDetail?.bvid ?? videoArc!.bvid!,
      ownerId: videoDetail?.owner?.mid ?? videoArc?.arc?.author?.mid,
      ownerName: videoDetail?.owner?.name ?? videoArc?.arc?.author?.name,
      pageData: pageData,
      seasonInfo: seasonInfo,
    );
    _createDownload(entry);
  }

  void downloadBangumi({
    required int index,
    required PgcInfoModel pgcItem,
    required pgc.EpisodeItem episode,
    required VideoQuality quality,
    AudioQuality? audioQuality,
  }) {
    final cid = episode.cid!;
    if (downloadList.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    if (waitDownloadQueue.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    final currentTime = DateTime.now().millisecondsSinceEpoch;
    final source = SourceInfo(
      avId: episode.aid!,
      cid: cid,
    );
    final ep = EpInfo(
      avId: source.avId,
      page: index,
      danmaku: source.cid,
      cover: episode.cover!,
      episodeId: episode.id!,
      index: episode.title!,
      indexTitle: episode.longTitle ?? '',
      showTitle: episode.showTitle,
      from: episode.from ?? 'bangumi',
      seasonType: pgcItem.type ?? (episode.from == 'pugv' ? -1 : 0),
      width: 0,
      height: 0,
      rotate: 0,
      link: episode.link ?? '',
      bvid: episode.bvid ?? IdUtils.av2bv(source.avId),
      sortIndex: index,
    );
    final entry = BiliDownloadEntryInfo(
      mediaType: 2,
      hasDashAudio: false,
      isCompleted: false,
      totalBytes: 0,
      downloadedBytes: 0,
      title: pgcItem.seasonTitle ?? pgcItem.title ?? '',
      typeTag: quality.code.toString(),
      cover: episode.cover!,
      preferedVideoQuality: quality.code,
      preferedAudioQuality: audioQuality?.code,
      qualityPithyDescription: quality.desc,
      guessedTotalBytes: 0,
      totalTimeMilli:
          (episode.duration ?? 0) *
          (episode.from == 'pugv' ? 1000 : 1), // pgc millisec,, pugv sec
      danmakuCount: pgcItem.stat?.danmaku ?? 0,
      timeUpdateStamp: currentTime,
      timeCreateStamp: currentTime,
      canPlayInAdvance: true,
      interruptTransformTempFile: false,
      spid: 0,
      seasonId: pgcItem.seasonId!.toString(),
      bvid: episode.bvid ?? IdUtils.av2bv(source.avId),
      avid: source.avId,
      ep: ep,
      source: source,
      ownerId: pgcItem.upInfo?.mid,
      ownerName: pgcItem.upInfo?.uname,
      pageData: null,
    );
    _createDownload(entry);
  }

  Future<void> _createDownload(BiliDownloadEntryInfo entry) async {
    await waitForInitialization;
    final entryDir = await _getDownloadEntryDir(entry);
    final entryDirPath = entryDir.path;
    final entryJsonFile = File(path.join(entryDirPath, _entryFile));
    await entryJsonFile.writeAsString(jsonEncode(entry.toJson()));
    entry
      ..pageDirPath = entryDir.parent.path
      ..entryDirPath = entryDirPath
      ..status = DownloadStatus.wait;
    if (!_belongsToRoot(entry, downloadPath)) return;
    if (waitDownloadQueue.any((e) => e.entryDirPath == entry.entryDirPath)) {
      return;
    }
    waitDownloadQueue.add(entry);
    if (curDownload.value?.status.isDownloading != true) {
      queueDownload(entry);
    }
  }

  Future<Directory> _getDownloadEntryDir(BiliDownloadEntryInfo entry) async {
    late final String dirName;
    late final String pageDirName;
    if (entry.ep case final ep?) {
      dirName = 's_${entry.seasonId}';
      pageDirName = ep.episodeId.toString();
    } else if (entry.pageData case final page?) {
      dirName = entry.avid.toString();
      pageDirName = 'c_${page.cid}';
    }
    final pageDir = Directory(
      path.join(await _getDownloadPath(), dirName, pageDirName),
    );
    if (!pageDir.existsSync()) {
      await pageDir.create(recursive: true);
    }
    return pageDir;
  }

  static Future<String> _getDownloadPath() async {
    final dir = Directory(downloadPath);
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }

  Future<void> queueDownload(BiliDownloadEntryInfo entry) {
    if (_isDeletingPage(entry)) return Future.value();
    final generation = ++_downloadGeneration;
    return _downloadLock.synchronized(
      () => _prepareDownload(entry, generation),
    );
  }

  bool _isDeletingPage(BiliDownloadEntryInfo entry) =>
      _pageDeletions.containsKey(
        path.normalize(path.absolute(entry.pageDirPath)),
      );

  Future<void> _prepareDownload(
    BiliDownloadEntryInfo entry,
    int generation,
  ) async {
    if (generation != _downloadGeneration || _isDeletingPage(entry)) return;
    await _pendingCancellation;
    if (generation != _downloadGeneration || _isDeletingPage(entry)) return;
    await _downloadManager?.cancel(isDelete: false);
    await _audioDownloadManager?.cancel(isDelete: false);
    if (generation != _downloadGeneration || _isDeletingPage(entry)) return;
    _downloadManager = null;
    _audioDownloadManager = null;
    if (curDownload.value case final curEntry?) {
      if (curEntry.status.isDownloading) {
        curEntry.status = .pause;
      }
    }

    _curCid = entry.cid;
    curDownload.value = entry;
    waitDownloadQueue.refresh();
    await _startDownload(entry, generation);
  }

  Future<bool> downloadDanmaku({
    required BiliDownloadEntryInfo entry,
    bool isUpdate = false,
  }) async {
    final generation = _downloadGeneration;
    bool isCurrent() => isUpdate || _isCurrentDownload(generation, entry);
    final cid = entry.pageData?.cid ?? entry.source?.cid;
    if (cid == null) return false;
    final danmakuFile = File(
      path.join(entry.entryDirPath, PathUtils.danmakuName),
    );
    if (isUpdate || !danmakuFile.existsSync()) {
      try {
        if (!isUpdate) {
          _updateCurStatus(DownloadStatus.getDanmaku);
        }
        final seg = (entry.totalTimeMilli / DmUtils.segLength).ceil();
        if (seg <= 0) {
          throw StateError('Invalid danmaku segment count: $seg');
        }

        final danmaku = (await DmGrpc.dmSegMobile(
          cid: cid,
          segmentIndex: 1,
        )).data;
        if (!isCurrent()) return false;
        for (var start = 2; start <= seg; start += _maxDanmakuConcurrency) {
          final end = start + _maxDanmakuConcurrency - 1;
          final responses = await Future.wait([
            for (var index = start; index <= seg && index <= end; index++)
              DmGrpc.dmSegMobile(cid: cid, segmentIndex: index),
          ]);
          if (!isCurrent()) return false;
          for (final response in responses) {
            danmaku.elems.addAll(response.data.elems);
          }
          responses.clear();
        }
        if (!isCurrent()) return false;
        await danmakuFile.writeAsBytes(danmaku.writeToBuffer());

        return true;
      } catch (e) {
        if (!isCurrent()) return false;
        if (!isUpdate) {
          _updateCurStatus(DownloadStatus.failDanmaku);
        }
        if (kDebugMode) SmartDialog.showToast(e.toString());
        return false;
      }
    }
    return true;
  }

  Future<bool> _downloadCover({
    required BiliDownloadEntryInfo entry,
    required bool Function() isCurrent,
  }) async {
    try {
      final filePath = path.join(entry.entryDirPath, PathUtils.coverName);
      if (File(filePath).existsSync()) {
        return true;
      }
      final file = (await CacheManager.manager.getFileFromCache(
        entry.cover,
      ))?.file;
      if (!isCurrent()) return false;
      if (file != null) {
        await file.copy(filePath);
      } else {
        await Request.dio.download(entry.cover, filePath);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateSegments(BiliDownloadEntryInfo entry) {
    if (entry.pageData != null) {
      return updateUgcSegments(entry);
    } else {
      return updatePgcSegmentsAndVolume(entry);
    }
  }

  Future<bool> updateUgcSegments(
    BiliDownloadEntryInfo entry, {
    bool Function()? isCurrent,
  }) async {
    if (entry.pageData == null) return false;
    final useCommunity = Pref.enableSponsorBlock;
    if (!useCommunity && !Pref.enableBiliSmartSkip) return true;
    bool cancelled() => isCurrent != null && !isCurrent();
    final res = useCommunity
        ? await SponsorBlock.getSkipSegments(
            bvid: entry.bvid,
            cid: entry.pageData!.cid,
            durationMs: entry.totalTimeMilli,
          )
        : const Success<List<SegmentItemModel>>([]);
    if (cancelled()) return false;
    final segments = await SmartSkipFallback.resolveDownload(
      mirror: res,
      cached: entry.segments ?? const [],
      detectLocal: () => SmartSkipDownloadDetector.detectFallback(
        entry,
        cancelled: () => cancelled() || !Pref.enableBiliSmartSkip,
      ),
      cancelled: cancelled,
      localEnabled: () => Pref.enableBiliSmartSkip,
      enabledCommunityCategories: {
        if (useCommunity)
          for (final setting in Pref.blockSettings)
            if (setting.second != SkipType.disable) setting.first.name,
      },
    );
    if (cancelled()) return false;
    if (res.isSuccess || segments.isNotEmpty) {
      entry.segments = useCommunity
          ? segments
          : [
              for (final item in entry.segments ?? <SegmentItemModel>[])
                if (!item.isLocal) item,
              ...segments,
            ];
      await _updateBiliDownloadEntryJson(entry);
    }
    return res.isSuccess || segments.isNotEmpty;
  }

  Future<bool> updatePgcSegmentsAndVolume(BiliDownloadEntryInfo entry) async {
    final ep = entry.ep;
    if (ep == null) return false;
    final res = await VideoHttp.videoUrl(
      avid: entry.avid,
      bvid: entry.bvid,
      cid: entry.cid,
      seasonId: entry.seasonId,
      epid: ep.episodeId,
      qn: entry.preferedVideoQuality,
      tryLook: false,
      videoType: switch (ep.from) {
        'pugv' => .pugv,
        _ => .pgc,
      },
      voiceBalance: true,
    );
    if (res case Success(:final response)) {
      bool needsUpdate = false;

      final clipInfoList = response.clipInfoList;
      if (clipInfoList != null && clipInfoList.isNotEmpty) {
        entry.segments = clipInfoList;
        needsUpdate = true;
      }

      final volume = response.volume;
      if (volume != null) {
        entry.volume = volume;
        needsUpdate = true;
      }

      if (needsUpdate) {
        await _updateBiliDownloadEntryJson(entry);
      }
      return true;
    }
    return false;
  }

  Future<bool> updatePlayInfo(
    BiliDownloadEntryInfo entry, {
    bool Function()? isCurrent,
  }) async {
    try {
      final pageData = entry.pageData;
      if (pageData == null) return true;
      final res = await VideoHttp.playInfo(
        bvid: entry.bvid,
        cid: pageData.cid,
      );
      if (isCurrent != null && !isCurrent()) return false;
      if (res case Success(:final response)) {
        bool needsUpdate = false;

        final viewPoints = response.viewPoints;
        if (viewPoints != null && viewPoints.isNotEmpty) {
          entry.viewPoints = viewPoints;
          needsUpdate = true;
        }

        final subtitles =
            response.subtitle?.subtitles ??
            (!Accounts.main.isLogin
                ? DmGrpc.dmViewToSubtitle(
                    (await DmGrpc.dmView(
                      entry.avid,
                      pageData.cid,
                    )).dataOrNull,
                  )
                : null);

        if (isCurrent != null && !isCurrent()) return false;
        if (subtitles != null && subtitles.isNotEmpty) {
          entry.subtitles = subtitles
              .map((e) => e.toLocal(entry.entryDirPath))
              .toList();
          needsUpdate = true;
          await Future.wait(
            subtitles.map((sub) => _downloadSubtitle(entry, sub, isCurrent)),
          );
          if (isCurrent != null && !isCurrent()) return false;
        }

        if (needsUpdate) {
          await _updateBiliDownloadEntryJson(entry);
        }

        return true;
      }
      return false;
    } catch (e, s) {
      if (kDebugMode) debugPrint('$e\n\n$s');
      return false;
    }
  }

  Future<void> _downloadSubtitle(
    BiliDownloadEntryInfo entry,
    Subtitle sub,
    bool Function()? isCurrent,
  ) async {
    try {
      final bytes = await SubtitleUtils.getSubtitle(sub.subtitleUrl!);
      if (bytes == null || (isCurrent != null && !isCurrent())) return;
      final file = File(sub.toPath(entry.entryDirPath));
      if (!file.existsSync()) await file.create(recursive: true);
      if (isCurrent != null && !isCurrent()) return;
      await file.writeAsBytes(bytes);
    } catch (e, s) {
      if (kDebugMode) debugPrint('$e\n\n$s');
    }
  }

  Future<bool> updateVolume(BiliDownloadEntryInfo entry) {
    if (entry.pageData != null) {
      return updateUgcVolume(entry);
    } else {
      return updatePgcSegmentsAndVolume(entry);
    }
  }

  Future<bool> updateUgcVolume(BiliDownloadEntryInfo entry) async {
    assert(entry.ep == null);
    final res = await VideoHttp.videoUrl(
      avid: entry.avid,
      bvid: entry.bvid,
      cid: entry.cid,
      qn: entry.preferedVideoQuality,
      tryLook: false,
      videoType: .ugc,
      voiceBalance: true,
    );
    if (res case Success(:final response)) {
      final volume = response.volume;
      if (volume != null) {
        entry.volume = volume;
        await _updateBiliDownloadEntryJson(entry);
      }
      return true;
    }
    return false;
  }

  Future<bool> updateSeasonInfo(
    BiliDownloadEntryInfo entry, {
    bool refresh = false,
  }) {
    if (entry.pageData != null) {
      return updateUgcSeasonInfo(entry, refresh: refresh);
    } else {
      return Future.syncValue(true);
    }
  }

  void refreshIfUpdated(bool isSuccess) {
    if (isSuccess) flagNotifier.refresh();
  }

  Future<bool> updateUgcSeasonInfo(
    BiliDownloadEntryInfo entry, {
    bool refresh = false,
  }) async {
    assert(entry.ep == null);
    try {
      final bvid = entry.bvid;
      final res = await VideoHttp.videoIntro(bvid: bvid);
      if (res case Success(:final response)) {
        if (response.hasSeason) {
          int indexInSeason = 0;
          for (final section in response.ugcSeason!.sections!) {
            for (final episode in section.episodes!) {
              if (episode.bvid == bvid) {
                entry.seasonInfo = response.seasonInfo(indexInSeason);
                await _updateBiliDownloadEntryJson(entry);
                if (refresh) flagNotifier.refresh();
                return true;
              }
              indexInSeason++;
            }
          }
        }
        return true;
      }
    } catch (_) {
      if (kDebugMode) rethrow;
    }
    return false;
  }

  Future<void> _startDownload(
    BiliDownloadEntryInfo entry,
    int generation,
  ) async {
    bool isCurrent() => _isCurrentDownload(generation, entry);
    try {
      if (!await downloadDanmaku(entry: entry)) {
        return;
      }

      if (!isCurrent()) return;

      _updateCurStatus(DownloadStatus.getPlayUrl);

      final noSegmentBefore = entry.segments == null;
      final noVolumeBefore = entry.volume == null;

      final qaBefore = entry.preferedVideoQuality;
      final mediaFileInfo = await DownloadHttp.getVideoUrl(
        entry: entry,
        ep: entry.ep,
        source: entry.source,
        pageData: entry.pageData,
      );
      if (!isCurrent()) return;
      if (qaBefore != entry.preferedVideoQuality) waitDownloadQueue.refresh();

      // pgc segments, volume
      if ((noSegmentBefore && entry.segments != null) ||
          (noVolumeBefore && entry.volume != null)) {
        await _updateBiliDownloadEntryJson(entry);
      }

      if (!isCurrent()) return;
      final videoDir = Directory(path.join(entry.entryDirPath, entry.typeTag));
      if (!videoDir.existsSync()) {
        await videoDir.create(recursive: true);
      }

      if (!isCurrent()) return;
      final mediaJsonFile = File(path.join(videoDir.path, _indexFile));
      await Future.wait([
        mediaJsonFile.writeAsString(jsonEncode(mediaFileInfo.toJson())),
        _downloadCover(entry: entry, isCurrent: isCurrent),
        if (cachePlayInfo || Pref.enableBiliSmartSkip)
          updatePlayInfo(entry, isCurrent: isCurrent),
      ]);

      if (!isCurrent()) {
        return;
      }

      if (entry.pageData != null &&
          (Pref.enableSponsorBlock || Pref.enableBiliSmartSkip)) {
        unawaited(updateUgcSegments(entry, isCurrent: isCurrent));
      }

      switch (mediaFileInfo) {
        case Type1 mediaFileInfo:
          if (mediaFileInfo.segmentList.length != 1) {
            throw UnsupportedError('Multi-segment downloads are not supported');
          }
          final first = mediaFileInfo.segmentList.single;
          _downloadManager = DownloadManager(
            url: first.url,
            path: path.join(videoDir.path, PathUtils.videoNameType1),
            onReceiveProgress: (progress, total) {
              if (isCurrent()) _onReceive(progress, total);
            },
            onDone: ([error]) {
              if (isCurrent()) _onDone(error);
            },
          );
          break;
        case Type2 mediaFileInfo:
          _downloadManager = DownloadManager(
            url: mediaFileInfo.video.first.baseUrl,
            path: path.join(videoDir.path, PathUtils.videoNameType2),
            onReceiveProgress: (progress, total) {
              if (isCurrent()) _onReceive(progress, total);
            },
            onDone: ([error]) {
              if (isCurrent()) _onDone(error);
            },
          );
          final audio = mediaFileInfo.audio;
          if (audio != null && audio.isNotEmpty) {
            _audioDownloadManager = DownloadManager(
              url: audio.first.baseUrl,
              path: path.join(videoDir.path, PathUtils.audioNameType2),
              onReceiveProgress: null,
              onDone: ([error]) {
                if (isCurrent()) _onAudioDone(error);
              },
            );
          }
          late final first = mediaFileInfo.video.first;
          entry.pageData
            ?..width = first.width
            ..height = first.height;
          entry.ep
            ?..width = first.width
            ..height = first.height;
          _updateBiliDownloadEntryJson(entry);
          break;
        default:
          break;
      }
    } catch (e, s) {
      if (!isCurrent()) return;
      _updateCurStatus(DownloadStatus.failPlayUrl);
      if (kDebugMode) {
        debugPrint('get download url error: $e\n\n$s');
      }
    }
  }

  Future<void> _updateBiliDownloadEntryJson(BiliDownloadEntryInfo entry) {
    final entryJsonFile = File(path.join(entry.entryDirPath, _entryFile));
    return entryJsonFile.writeAsString(jsonEncode(entry.toJson()));
  }

  void _onReceive(int progress, int total) {
    if (curDownload.value case final entry?) {
      if (progress == 0 && total != 0) {
        _updateBiliDownloadEntryJson(entry..totalBytes = total);
      }
      entry
        ..downloadedBytes = progress
        ..status = DownloadStatus.downloading;
      curDownload.refresh();
    }
  }

  void _onDone([Object? error]) {
    if (error != null) {
      _updateCurStatus(_downloadManager?.status ?? DownloadStatus.pause);
      return;
    }

    final status = switch (_audioDownloadManager?.status) {
      DownloadStatus.downloading => DownloadStatus.audioDownloading,
      DownloadStatus.failDownload => DownloadStatus.failDownloadAudio,
      _ => _downloadManager?.status ?? DownloadStatus.pause,
    };
    _updateCurStatus(status);

    if (curDownload.value case final curEntryInfo?) {
      curEntryInfo.downloadedBytes = curEntryInfo.totalBytes;
      if (status == DownloadStatus.completed) {
        _completeDownload();
      } else {
        _updateBiliDownloadEntryJson(curEntryInfo);
      }
    }
  }

  void _onAudioDone([Object? error]) {
    if (_downloadManager?.status == DownloadStatus.completed) {
      if (error == null) {
        _completeDownload();
      } else {
        final status = _audioDownloadManager?.status ?? DownloadStatus.pause;
        _updateCurStatus(
          status == DownloadStatus.failDownload
              ? DownloadStatus.failDownloadAudio
              : status,
        );
      }
    }
  }

  Future<void> _completeDownload() async {
    final entry = curDownload.value;
    if (entry == null) {
      return;
    }
    final generation = _downloadGeneration;
    entry
      ..downloadedBytes = entry.totalBytes
      ..isCompleted = true;
    await _updateBiliDownloadEntryJson(entry);
    if (!_isCurrentDownload(generation, entry)) return;
    waitDownloadQueue.remove(entry);
    if (_belongsToRoot(entry, downloadPath)) downloadList.insert(0, entry);
    flagNotifier.refresh();
    _curCid = null;
    curDownload.value = null;
    _downloadManager = null;
    _audioDownloadManager = null;
    nextDownload();
  }

  void nextDownload() {
    if (waitDownloadQueue.isNotEmpty) {
      queueDownload(waitDownloadQueue.first);
    }
  }

  Future<void> deleteDownload({
    required BiliDownloadEntryInfo entry,
    bool removeList = false,
    bool removeQueue = false,
    bool refresh = true,
    bool downloadNext = true,
  }) async {
    if (removeList) {
      downloadList.remove(entry);
    }
    if (removeQueue) {
      waitDownloadQueue.remove(entry);
    }
    if (curDownload.value?.cid == entry.cid) {
      await cancelDownload(
        isDelete: true,
        downloadNext: downloadNext,
      );
    }
    final downloadDir = Directory(entry.pageDirPath);
    if (downloadDir.existsSync()) {
      if (!await downloadDir.lengthGte(2)) {
        await downloadDir.tryDel(recursive: true);
      } else {
        final entryDir = Directory(entry.entryDirPath);
        if (entryDir.existsSync()) {
          await entryDir.tryDel(recursive: true);
        }
      }
    }
    if (refresh) {
      flagNotifier.refresh();
    }
  }

  Future<void> deletePage({
    required String pageDirPath,
    bool refresh = true,
  }) async {
    final pagePath = path.normalize(path.absolute(pageDirPath));
    final existing = _pageDeletions[pagePath];
    if (existing != null) return existing;
    final deletion = Future<void>.microtask(
      () => _deletePage(pagePath, refresh),
    );
    _pageDeletions[pagePath] = deletion;
    try {
      await deletion;
    } finally {
      _pageDeletions.remove(pagePath);
    }
  }

  Future<void> _deletePage(String pagePath, bool refresh) async {
    bool belongsToPage(BiliDownloadEntryInfo entry) =>
        path.normalize(path.absolute(entry.pageDirPath)) == pagePath;
    // Do not allow a directory scan started before deletion to restore its rows.
    _listGeneration++;
    waitDownloadQueue.removeWhere(belongsToPage);
    final active = curDownload.value;
    int? cancellationGeneration;
    if (active != null && belongsToPage(active)) {
      final cancellation = cancelDownload(isDelete: true, downloadNext: false);
      cancellationGeneration = _downloadGeneration;
      await cancellation;
    }
    await Directory(pagePath).tryDel(recursive: true);
    downloadList.removeWhere(belongsToPage);
    if (refresh) flagNotifier.refresh();
    if (cancellationGeneration == _downloadGeneration &&
        curDownload.value == null) {
      nextDownload();
    }
  }

  Future<void> cancelDownload({
    required bool isDelete,
    bool downloadNext = true,
  }) async {
    final generation = ++_downloadGeneration;
    final entry = curDownload.value;
    final manager = _downloadManager;
    final audioManager = _audioDownloadManager;
    _downloadManager = null;
    _audioDownloadManager = null;
    if (isDelete) {
      _curCid = null;
      curDownload.value = null;
    } else {
      _updateCurStatus(DownloadStatus.pause);
    }
    final cancellation = Future.wait<void>([
      ?_pendingCancellation,
      if (manager != null) manager.cancel(isDelete: isDelete),
      if (audioManager != null) audioManager.cancel(isDelete: isDelete),
    ]).then<void>((_) {});
    _pendingCancellation = cancellation;
    try {
      await cancellation;
    } finally {
      if (identical(_pendingCancellation, cancellation)) {
        _pendingCancellation = null;
      }
    }
    if (generation != _downloadGeneration) return;
    if (!isDelete && entry != null) {
      await _updateBiliDownloadEntryJson(entry);
      if (generation != _downloadGeneration) return;
    }
    if (downloadNext) {
      nextDownload();
    }
  }
}

typedef SetNotifier = Set<VoidCallback>;

extension SetNotifierExt on SetNotifier {
  void refresh() {
    for (final i in this) {
      i();
    }
  }
}
