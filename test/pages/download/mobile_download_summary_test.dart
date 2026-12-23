import 'dart:typed_data';

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/download/bili_download_entry_info.dart';
import 'package:ex_piliplus/pages/download/download/widgets/mobile_download_summary.dart';
import 'package:ex_piliplus/services/download/download_service.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _DownloadProbe extends DownloadService {
  int resumed = 0;
  int paused = 0;
  @override
  Future<void> queueDownload(BiliDownloadEntryInfo entry) async {
    resumed++;
  }

  @override
  Future<void> cancelDownload({
    required bool isDelete,
    bool downloadNext = true,
  }) async {
    expect(isDelete, isFalse);
    expect(downloadNext, isFalse);
    paused++;
  }
}

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  test('rate follows elapsed time and suppresses file resets', () {
    expect(downloadBytesPerSecond(1024, 2048, 500), 2048);
    expect(downloadBytesPerSecond(1024, 2048, 2000), 512);
    expect(downloadBytesPerSecond(2048, 0, 1000), isNull);
    expect(downloadBytesPerSecond(0, 0, 0), isNull);
  });
  testWidgets(
    'queue renders on narrow display and pause/retry only affect active download',
    (tester) async {
      final service = _DownloadProbe();
      final entry = BiliDownloadEntryInfo(
        isCompleted: false,
        totalBytes: 2000000,
        downloadedBytes: 500000,
        title: '一条很长很长的离线下载视频名称，完整渲染时不会压到暂停按钮',
        cover: '',
        preferedVideoQuality: 16,
        guessedTotalBytes: 0,
        totalTimeMilli: 12000,
        danmakuCount: 0,
        avid: 1,
        bvid: 'BV1',
        source: SourceInfo(avId: 1, cid: 2),
      )..status = DownloadStatus.downloading;
      service.curDownload.value = entry;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: MediaQuery(
                  data: const MediaQueryData(
                    textScaler: TextScaler.linear(1.65),
                  ),
                  child: ListView(
                    children: [
                      const DownloadStorageCard(
                        bytes: 10000000000,
                        revision: 0,
                      ),
                      DownloadQueuePreview(
                        service: service,
                        current: entry,
                        count: 1,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('25%'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.pause_rounded));
      expect(service.paused, 1);
      entry.status = DownloadStatus.failDownload;
      service.curDownload.refresh();
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.refresh_rounded));
      expect(service.resumed, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
