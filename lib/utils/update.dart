import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:yuri/pages/about/update_page.dart';
import 'package:yuri/services/release_upgrade.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/release_service.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_pref.dart';

abstract final class Update {
  static const _previewKey = 'yuri.release.preview';
  static const _noticeKey = 'yuri.release.lastNotice';

  static Future<void> startup() async {
    if (kDebugMode) return;
    await WidgetsBinding.instance.endOfFrame;
    await ReleaseService.identify();
    if (Get.key.currentState?.overlay == null) return;
    final release = ReleaseService.current;
    if (ReleaseUpgrade.welcomePending) {
      final initial = Pref.autoUpdate
          ? await ReleaseService.details(release).timeout(
              const Duration(seconds: 3),
              onTimeout: () => release,
            )
          : release;
      if (Get.key.currentState?.overlay == null) return;
      await openUpdatePage(initial, welcome: true);
      await ReleaseUpgrade.acknowledgeWelcome();
      if (release.isPreview) {
        await GStorage.localCache.put(_previewKey, release.version);
      }
      return;
    }
    if (release.isPreview) {
      if (GStorage.localCache.get(_previewKey) != release.version) {
        await showUpdateNotice(release);
        await GStorage.localCache.put(_previewKey, release.version);
      }
      return;
    }
    if (Pref.autoUpdate) await checkUpdate();
  }

  static Future<void> checkUpdate([bool isAuto = true]) async {
    try {
      final available = await ReleaseService.check(force: !isAuto);
      if (isAuto) {
        if (available == null || !Pref.autoUpdate) return;
        final last = GStorage.localCache.get(_noticeKey);
        final now = DateTime.now().millisecondsSinceEpoch;
        if (last is List &&
            last.length == 2 &&
            last[0] == available.version &&
            last[1] is int &&
            now - (last[1] as int) < Duration.millisecondsPerDay) {
          return;
        }
        await showUpdateNotice(available);
        await GStorage.localCache.put(_noticeKey, [available.version, now]);
      } else {
        await openUpdatePage(
          available ?? await ReleaseService.details(ReleaseService.current),
        );
      }
    } on Exception {
      final context = Get.context;
      if (!isAuto && context != null && context.mounted) {
        SmartDialog.showToast(context.l10n.updateCheckFailed);
      }
    }
  }
}
