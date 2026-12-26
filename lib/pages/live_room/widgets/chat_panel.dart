import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/common/widgets/desktop_menu.dart';
import 'package:ex_piliplus/common/widgets/flutter/popup_menu.dart';
import 'package:ex_piliplus/common/widgets/gesture/tap_gesture_recognizer.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart'
    show platformClampingPhysics;
import 'package:ex_piliplus/common/widgets/badge.dart';
import 'package:ex_piliplus/common/widgets/flutter/live_list_view.dart';
import 'package:ex_piliplus/http/live.dart';
import 'package:ex_piliplus/models_new/live/live_danmaku/danmaku_msg.dart';
import 'package:ex_piliplus/models_new/live/live_superchat/item.dart';
import 'package:ex_piliplus/pages/live_room/controller.dart';
import 'package:ex_piliplus/pages/live_room/superchat/superchat_card.dart';
import 'package:ex_piliplus/pages/member/widget/medal_widget.dart';
import 'package:ex_piliplus/pages/video/widgets/header_control.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class LiveRoomChatPanel extends StatelessWidget {
  const LiveRoomChatPanel({
    super.key,
    required this.liveRoomController,
    required this.isPP,
  });

  final LiveRoomController liveRoomController;
  final bool isPP;

  bool get disableAutoScroll => liveRoomController.disableAutoScroll.value;

  @override
  Widget build(BuildContext context) {
    late final bg = isPP
        ? Colors.black.withValues(alpha: 0.4)
        : const Color(0x15FFFFFF);
    late final nameColor = isPP
        ? Colors.white.withValues(alpha: 0.9)
        : Colors.white.withValues(alpha: 0.6);
    late final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    late final colorScheme = ColorScheme.of(context);
    late final primary = colorScheme.isDark
        ? colorScheme.primary
        : colorScheme.inversePrimary;
    final mobile = PlatformUtils.isMobile;
    return Stack(
      children: [
        if (mobile && isPP)
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black38,
                      Colors.black54,
                    ],
                    stops: [0, .27, 1],
                  ),
                ),
              ),
            ),
          ),
        Obx(
          () => LiveListView.separated(
            key: const PageStorageKey(LiveRoomChatPanel),
            // multiply by 2 to account for separators
            initialIndex: liveRoomController.trimDmIndex * 2,
            padding: mobile
                ? const EdgeInsets.fromLTRB(16, 8, 16, 10)
                : const EdgeInsets.symmetric(horizontal: 12),
            controller: liveRoomController.scrollController,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemCount: liveRoomController.builtLength =
                liveRoomController.messages.length,
            physics: platformClampingPhysics,
            itemBuilder: (_, index) {
              liveRoomController.chatSimpleIndex = index;
              final item = liveRoomController.messages[index];
              if (item is DanmakuMsg) {
                if (mobile) {
                  return MobileLiveMessage(
                    message: item,
                    overlay: isPP,
                    host: item.extra.mid == liveRoomController.ruid,
                    onMenu: (point) => _showMsgMenu(context, point, item),
                  );
                }
                WidgetSpan? medal;
                if (item.medalInfo case final medalInfo?) {
                  try {
                    medal = WidgetSpan(
                      child: Padding(
                        padding: const .only(right: 4),
                        child: MedalWidget.fromMedalInfo(
                          medal: medalInfo,
                          padding: MedalWidget.mediumPadding,
                        ),
                      ),
                    );
                  } catch (e, s) {
                    if (kDebugMode) {
                      Utils.reportError(e, s);
                    }
                  }
                }
                return Align(
                  alignment: Alignment.centerLeft,
                  child: Builder(
                    builder: (itemContext) {
                      return Container(
                        padding: const .symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: const .all(.circular(14)),
                        ),
                        child: Text.rich(
                          TextSpan(
                            children: [
                              if (item.extra.mid == liveRoomController.ruid)
                                const WidgetSpan(
                                  child: Padding(
                                    padding: .only(right: 4),
                                    child: PBadge(
                                      text: '主播',
                                      isStack: false,
                                      type: .line_primary,
                                    ),
                                  ),
                                ),
                              ?medal,
                              TextSpan(
                                text: '${item.name}: ',
                                style: TextStyle(
                                  color: nameColor,
                                  fontSize: 14,
                                ),
                                recognizer: item.extra.mid == 0
                                    ? null
                                    : (NoDeadlineTapGestureRecognizer()
                                        ..onTapUp = (e) => _showMsgMenu(
                                          context,
                                          Offset(
                                            e.globalPosition.dx,
                                            e.globalPosition.dy -
                                                e.localPosition.dy +
                                                itemContext.size!.height -
                                                4,
                                          ),
                                          item,
                                        )),
                              ),
                              if (item.reply case final reply?)
                                TextSpan(
                                  text: '@${reply.name} ',
                                  style: TextStyle(
                                    color: primary,
                                    fontSize: 14,
                                  ),
                                  recognizer: NoDeadlineTapGestureRecognizer()
                                    ..onTap = () =>
                                        Get.toNamed('/member?mid=${reply.mid}'),
                                ),
                              _buildMsg(devicePixelRatio, item),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                );
              }
              if (item is SuperChatItem) {
                return SuperChatCard(
                  item: item,
                  persistentSC: true,
                  onReport: () => liveRoomController.reportSC(item),
                );
              }
              return null;
            },
          ),
        ),
        if (!mobile && kDebugMode && liveRoomController.showSuperChat) ...[
          Positioned(
            top: 50,
            right: 0,
            child: TextButton(
              onPressed: () {
                final item = SuperChatItem.random;
                liveRoomController
                  ..superChatMsg.insert(0, item)
                  ..addDm(item);
              },
              child: const Text('add superchat'),
            ),
          ),
          Positioned(
            right: 0,
            top: 90,
            child: TextButton(
              onPressed: () {
                if (liveRoomController.superChatMsg.isNotEmpty) {
                  liveRoomController.superChatMsg.removeLast();
                }
              },
              child: const Text('remove superchat'),
            ),
          ),
        ],
        if (!mobile && liveRoomController.showSuperChat)
          Positioned(
            top: 12,
            right: 12,
            child: Obx(() {
              final isEmpty = liveRoomController.superChatMsg.isEmpty;
              return AnimatedOpacity(
                opacity: isEmpty ? 0 : 1,
                duration: const Duration(milliseconds: 120),
                child: GestureDetector(
                  onTap: isEmpty
                      ? null
                      : () => liveRoomController.pageController?.animateToPage(
                          1,
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeInOut,
                        ),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.all(Radius.circular(8)),
                      color: const Color(0x2FFFFFFF),
                      border: Border.all(color: Colors.white24, width: 0.7),
                    ),
                    padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
                    child: Text.rich(
                      style: const TextStyle(color: Colors.white, height: 1),
                      strutStyle: const StrutStyle(height: 1, leading: 0),
                      TextSpan(
                        children: [
                          TextSpan(
                            text:
                                'SC(${liveRoomController.superChatMsg.length})',
                          ),
                          const WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: Icon(
                              size: 18,
                              Icons.keyboard_arrow_right,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        Obx(
          () => liveRoomController.disableAutoScroll.value
              ? Positioned(
                  right: 12,
                  bottom: mobile ? 8 : 0,
                  child: mobile
                      ? ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 200),
                          child: MobileChatJump(
                            count: liveRoomController.newMessageCount.value,
                            onTap: liveRoomController.handleJumpToBottom,
                          ),
                        )
                      : ElevatedButton.icon(
                          style: const ButtonStyle(visualDensity: .comfortable),
                          icon: const Icon(
                            Icons.arrow_downward_rounded,
                            size: 20,
                          ),
                          label: Text(context.l10n.liveBackToBottom),
                          onPressed: liveRoomController.handleJumpToBottom,
                        ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  static InlineSpan _buildMsg(
    double devicePixelRatio,
    DanmakuMsg obj, [
    Color foreground = Colors.white,
  ]) {
    final uemote = obj.uemote;
    if (uemote != null) {
      // "room_{{room_id}}_{{int}}" , "upower_[{{emote}}]" , "official_{{int}}"
      final double width, height;
      if (uemote.isOfficial) {
        width = uemote.width / devicePixelRatio;
        height = uemote.height / devicePixelRatio;
      } else {
        width = height = 162.0 / devicePixelRatio;
      }
      return WidgetSpan(
        child: NetworkImgLayer(
          src: uemote.url,
          type: .emote,
          width: width,
          height: height,
        ),
      );
    }
    final emots = obj.emots;
    if (emots != null && emots.isNotEmpty) {
      RegExp regExp = RegExp(emots.keys.map(RegExp.escape).join('|'));
      final List<InlineSpan> spanChildren = <InlineSpan>[];
      obj.text.splitMapJoin(
        regExp,
        onMatch: (match) {
          final key = match[0]!;
          final emote = emots[key]!;
          spanChildren.add(
            WidgetSpan(
              child: NetworkImgLayer(
                src: emote.url,
                type: .emote,
                width: emote.width,
                height: emote.height,
              ),
            ),
          );
          return '';
        },
        onNonMatch: (String nonMatchStr) {
          spanChildren.add(
            TextSpan(
              text: nonMatchStr,
              style: TextStyle(
                color: foreground,
                fontSize: 14,
              ),
            ),
          );
          return '';
        },
      );
      return TextSpan(children: spanChildren);
    } else {
      return TextSpan(
        text: obj.text,
        style: TextStyle(
          color: foreground,
          fontSize: 14,
        ),
      );
    }
  }

  void _showMsgMenu(
    BuildContext context,
    Offset point,
    DanmakuMsg item,
  ) {
    final autoScroll =
        liveRoomController.autoScroll &&
        !liveRoomController.disableAutoScroll.value;
    if (autoScroll) {
      liveRoomController.autoScroll = false;
    }
    showGlassMenu(
      context: context,
      position: DesktopMenu.anchor(context, point),
      shape: PlatformUtils.isDesktop ? DesktopMenu.shape : null,
      popUpAnimationStyle: PlatformUtils.isDesktop
          ? desktopPopupAnimationStyle(context)
          : null,
      items: <PopupMenuEntry<Never>>[
        CustomPopupMenuItem(
          height: 38,
          child: Text(item.name, style: const TextStyle(fontSize: 13)),
        ),
        const CustomPopupMenuDivider(height: 1),
        PopupMenuItem(
          height: 38,
          onTap: () => Utils.copyText(Utils.jsonEncoder.convert(item.toJson())),
          child: Text(
            context.l10n.liveCopyDanmakuInfo,
            style: const TextStyle(fontSize: 13),
          ),
        ),
        PopupMenuItem(
          height: 38,
          onTap: () => Get.toNamed('/member?mid=${item.extra.mid}'),
          child: Text(
            context.l10n.liveGoToUserProfile,
            style: const TextStyle(fontSize: 13),
          ),
        ),
        if (liveRoomController.isMainLogin) ...[
          PopupMenuItem(
            height: 38,
            onTap: () => liveRoomController.onAtUser(item),
            child: const Text('@TA', style: TextStyle(fontSize: 13)),
          ),
          PopupMenuItem(
            height: 38,
            onTap: () async {
              if (!liveRoomController.isMainLogin) return;
              final blockedMessage = context.l10n.liveBlocked;
              final res = await LiveHttp.liveShieldUser(
                uid: item.extra.mid,
                roomid: liveRoomController.roomId,
                type: 1,
              );
              if (res.isSuccess) {
                SmartDialog.showToast(blockedMessage);
              } else {
                res.toast();
              }
            },
            child: Text(
              context.l10n.liveBlockSender,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          PopupMenuItem(
            height: 38,
            onTap: () => HeaderControl.reportLiveDanmaku(
              context,
              roomId: liveRoomController.roomId,
              msg: item.text,
              extra: item.extra,
            ),
            child: Text(
              context.l10n.liveReportSelectedDanmaku,
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ],
    ).whenComplete(() {
      if (autoScroll && context.mounted) {
        liveRoomController
          ..autoScroll = true
          ..refreshMsgIfNeeded()
          ..scrollToBottom();
      }
    });
  }
}

/// Preserve recognizers across high-frequency chat batches and release them when
/// the row leaves the sliver cache. The body itself has no per-message blur.
class MobileLiveMessage extends StatefulWidget {
  const MobileLiveMessage({
    super.key,
    required this.message,
    required this.onMenu,
    required this.host,
    required this.overlay,
  });

  final DanmakuMsg message;
  final ValueChanged<Offset> onMenu;
  final bool host;
  final bool overlay;

  @override
  State<MobileLiveMessage> createState() => _MobileLiveMessageState();
}

class _MobileLiveMessageState extends State<MobileLiveMessage> {
  late final _author = NoDeadlineTapGestureRecognizer()
    ..onTapUp = (details) => widget.onMenu(details.globalPosition);
  late final _reply = NoDeadlineTapGestureRecognizer()
    ..onTap = () => Get.toNamed('/member?mid=${widget.message.reply!.mid}');

  @override
  void dispose() {
    _author.dispose();
    _reply.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.message;
    final scheme = ColorScheme.of(context);
    final overlay = widget.overlay;
    final foreground = overlay ? Colors.white : scheme.onSurface;
    final accent = overlay
        ? Color.lerp(scheme.primary, Colors.white, .55)!
        : scheme.primary;
    final medal = item.medalInfo;
    final interactive = item.extra.mid != 0;
    bool validColor(String? value) =>
        value != null &&
        value.startsWith('#') &&
        (value.length == 7 || value.length == 9) &&
        int.tryParse(value.substring(1), radix: 16) != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPressStart: interactive
          ? (details) => widget.onMenu(details.globalPosition)
          : null,
      child: Text.rich(
        style: TextStyle(
          height: 1.44,
          fontSize: 14,
          color: foreground,
          shadows: overlay
              ? const [Shadow(blurRadius: 4, color: Colors.black)]
              : null,
        ),
        TextSpan(
          children: [
            if (widget.host)
              const WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: EdgeInsets.only(right: 5),
                  child: PBadge(
                    text: '主播',
                    isStack: false,
                    type: .line_primary,
                  ),
                ),
              ),
            if (medal?.name != null &&
                medal?.level != null &&
                validColor(medal?.v2MedalColorStart) &&
                validColor(medal?.v2MedalColorText))
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: MedalWidget.fromMedalInfo(
                    medal: medal!,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                  ),
                ),
              ),
            TextSpan(
              text: '${item.name}: ',
              style: TextStyle(
                color: widget.host
                    ? accent
                    : Color.lerp(accent, foreground, .26),
                fontWeight: widget.host ? FontWeight.w700 : FontWeight.w500,
              ),
              recognizer: interactive ? _author : null,
            ),
            if (item.reply case final reply?)
              TextSpan(
                text: '@${reply.name} ',
                style: TextStyle(color: accent),
                recognizer: _reply,
              ),
            LiveRoomChatPanel._buildMsg(
              MediaQuery.devicePixelRatioOf(context),
              item,
              foreground,
            ),
          ],
        ),
      ),
    );
  }
}

class MobileChatJump extends StatelessWidget {
  const MobileChatJump({super.key, required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    return GlassSurface(
      level: GlassLevel.heavy,
      radius: 24,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 5,
              children: [
                Icon(
                  Icons.arrow_downward_rounded,
                  size: 17,
                  color: scheme.primary,
                ),
                Flexible(
                  child: Text(
                    count > 0
                        ? context.l10n.liveNewMessages(count)
                        : context.l10n.liveBackToBottom,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
