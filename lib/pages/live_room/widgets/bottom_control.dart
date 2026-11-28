import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/models/common/video/base_quality.dart';
import 'package:ex_piliplus/pages/live_room/controller.dart';
import 'package:ex_piliplus/pages/video/widgets/header_mixin.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/models/video_fit_type.dart';
import 'package:ex_piliplus/plugin/pl_player/widgets/common_btn.dart';
import 'package:ex_piliplus/plugin/pl_player/widgets/play_pause_btn.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/theme_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class BottomControl extends StatefulWidget {
  const BottomControl({
    super.key,
    required this.plPlayerController,
    required this.liveRoomCtr,
    required this.onRefresh,
    this.subTitleStyle = const TextStyle(fontSize: 12),
    this.titleStyle = const TextStyle(fontSize: 14),
  });

  final PlPlayerController plPlayerController;
  final LiveRoomController liveRoomCtr;
  final VoidCallback onRefresh;

  final TextStyle subTitleStyle;
  final TextStyle titleStyle;

  @override
  State<BottomControl> createState() => _BottomControlState();
}

class _BottomControlState extends State<BottomControl> with HeaderMixin {
  late final LiveRoomController liveRoomCtr = widget.liveRoomCtr;
  @override
  late final PlPlayerController plPlayerController = widget.plPlayerController;
  @override
  ThemeData get theme => ThemeUtils.darkTheme;

  @override
  Widget build(BuildContext context) {
    final isFullScreen = plPlayerController.isFullScreen.value;
    return Padding(
      padding: const .symmetric(horizontal: 14, vertical: 13),
      child: Material(
        type: .transparency,
        child: Row(
          children: [
            PlayOrPauseButton(plPlayerController: plPlayerController),
            ComBtn(
              height: 30,
              tooltip: context.l10n.commonRefresh,
              icon: const Icon(
                Icons.refresh,
                size: 18,
                color: Colors.white,
              ),
              onTap: widget.onRefresh,
            ),
            const Spacer(),
            ComBtn(
              height: 30,
              tooltip: context.l10n.commonBlock,
              icon: const Icon(
                size: 18,
                Icons.block,
                color: Colors.white,
              ),
              onTap: () {
                if (kDebugMode || liveRoomCtr.isMainLogin) {
                  Get.toNamed(
                    '/liveDmBlockPage',
                    parameters: {
                      'roomId': liveRoomCtr.roomId.toString(),
                    },
                    arguments: liveRoomCtr,
                  );
                } else {
                  SmartDialog.showToast(context.l10n.accountPleaseSignIn);
                }
              },
            ),
            const SizedBox(width: 3),
            Obx(
              () {
                final enableShowLiveDanmaku =
                    plPlayerController.enableShowLiveDanmaku.value;
                return ComBtn(
                  height: 30,
                  tooltip: enableShowLiveDanmaku
                      ? context.l10n.playerTurnOffDanmaku
                      : context.l10n.playerTurnOnDanmaku,
                  icon: enableShowLiveDanmaku
                      ? const Icon(
                          size: 18,
                          CustomIcons.dm_on,
                          color: Colors.white,
                        )
                      : const Icon(
                          size: 18,
                          CustomIcons.dm_off,
                          color: Colors.white,
                        ),
                  onTap: () {
                    final newVal = !enableShowLiveDanmaku;
                    plPlayerController.enableShowLiveDanmaku.value = newVal;
                    if (!plPlayerController.tempPlayerConf) {
                      GStorage.setting.put(
                        SettingBoxKey.enableShowLiveDanmaku,
                        newVal,
                      );
                    }
                  },
                );
              },
            ),
            ComBtn(
              height: 30,
              tooltip: context.l10n.playerDanmakuSettings,
              icon: const Icon(
                size: 18,
                CustomIcons.dm_settings,
                color: Colors.white,
              ),
              onTap: () => showSetDanmaku(isLive: true),
            ),
            Obx(
              () => PopupMenuButton<VideoFitType>(
                tooltip: context.l10n.playerAspectRatio,
                initialValue: plPlayerController.videoFit.value,
                color: Colors.black.withValues(alpha: 0.8),
                itemBuilder: (context) {
                  return VideoFitType.values
                      .map(
                        (boxFit) => PopupMenuItem<VideoFitType>(
                          height: 35,
                          padding: const EdgeInsets.only(left: 30),
                          value: boxFit,
                          onTap: () =>
                              plPlayerController.toggleVideoFit(boxFit),
                          child: Text(
                            boxFit.desc,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      )
                      .toList();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    plPlayerController.videoFit.value.localizedLabel(
                      context.l10n,
                    ),
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
              ),
            ),
            Obx(
              () {
                final quality = liveRoomCtr.currentQn.value;
                if (quality == null) {
                  return const SizedBox.shrink();
                }
                return PopupMenuButton<LiveQuality>(
                  tooltip: context.l10n.playerVideoQuality,
                  padding: .zero,
                  initialValue: quality,
                  onSelected: liveRoomCtr.changeQn,
                  color: Colors.black.withValues(alpha: 0.8),
                  itemBuilder: (context) {
                    return liveRoomCtr.acceptQnList
                        .map(
                          (e) => PopupMenuItem<LiveQuality>(
                            height: 35,
                            padding: const EdgeInsets.only(left: 30),
                            value: e,
                            child: Text(
                              e.localizedLabel(context.l10n),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        )
                        .toList();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      quality.localizedLabel(context.l10n),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                );
              },
            ),
            if (!plPlayerController.isDesktopPip)
              ComBtn(
                height: 30,
                tooltip: isFullScreen
                    ? context.l10n.playerExitFullscreen
                    : context.l10n.playerFullScreen,
                icon: isFullScreen
                    ? const Icon(
                        Icons.fullscreen_exit,
                        size: 24,
                        color: Colors.white,
                      )
                    : const Icon(
                        Icons.fullscreen,
                        size: 24,
                        color: Colors.white,
                      ),
                onTap: () =>
                    plPlayerController.triggerFullScreen(status: !isFullScreen),
                onSecondaryTap: () => plPlayerController.triggerFullScreen(
                  status: !isFullScreen,
                  inAppFullScreen: true,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
