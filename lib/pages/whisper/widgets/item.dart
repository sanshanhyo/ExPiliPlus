import 'package:ex_piliplus/common/widgets/glass_routes.dart';

import 'dart:convert';

import 'package:ex_piliplus/common/assets.dart';
import 'package:ex_piliplus/common/widgets/badge.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/dialog/simple_dialog_option.dart';
import 'package:ex_piliplus/common/widgets/flutter/list_tile.dart';
import 'package:ex_piliplus/common/widgets/pendant_avatar.dart';
import 'package:ex_piliplus/grpc/bilibili/app/im/v1.pb.dart'
    show Session, SessionId, SessionPageType;
import 'package:ex_piliplus/grpc/im.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/msg.dart';
import 'package:ex_piliplus/pages/msg_feed_top/sys_msg/view.dart';
import 'package:ex_piliplus/pages/whisper_detail/view.dart';
import 'package:ex_piliplus/pages/whisper/widgets/swipe_session.dart';
import 'package:ex_piliplus/pages/whisper_secondary/view.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/num_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart' hide ListTile;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class WhisperSessionItem extends StatelessWidget {
  const WhisperSessionItem({
    super.key,
    required this.item,
    required this.onSetTop,
    required this.onSetMute,
    required this.onRemove,
    this.onRead,
  });

  final Session item;
  final Function(bool isTop, SessionId id) onSetTop;
  final Function(bool isMuted, Int64 talkerUid) onSetMute;
  final ValueChanged<int> onRemove;
  final VoidCallback? onRead;

  Future<void> _updateAck(BuildContext context) async {
    final markedAsRead = context.l10n.messagesMarkedAsRead;
    final talkerUid = item.id.privateId.talkerUid;
    final res = await ImGrpc.sessionDetail(talkerId: talkerUid, sessionType: 1);
    if (res case Success(:final response)) {
      final res = await MsgHttp.ackSessionMsg(
        talkerId: talkerUid.toInt(),
        ackSeqno: response.ackSeqno.toInt(),
      );
      if (res.isSuccess) {
        SmartDialog.showToast(markedAsRead);
        item.clearUnread();
        onRead?.call();
        if (context.mounted) {
          (context as Element).markNeedsBuild();
        }
      } else {
        res.toast();
      }
    } else {
      res.toast();
    }
  }

  @override
  Widget build(BuildContext context) {
    final resource =
        item.sessionInfo.avatar.fallbackLayers.layers.firstOrNull?.resource;
    final avatar = resource == null
        ? ''
        : resource.hasResImage()
        ? resource.resImage.imageSrc.remote.url
        : resource.hasResAnimation()
        ? resource.resAnimation.webpSrc.remote.url
        : resource.resNativeDraw.drawSrc.remote.url;
    Map? vipInfo = item.sessionInfo.hasVipInfo()
        ? jsonDecode(item.sessionInfo.vipInfo)
        : null;

    final theme = Theme.of(context);

    void open() {
      if (item.hasUnread()) {
        item.clearUnread();
        onRead?.call();
        if (context.mounted) {
          (context as Element).markNeedsBuild();
        }
      }
      if (item.id.privateId.hasTalkerUid()) {
        WhisperDetailPage.open(
          context,
          talkerId: item.id.privateId.talkerUid.toInt(),
          name: item.sessionInfo.sessionName,
          face: avatar,
          mid: item.sessionInfo.avatar.hasMid()
              ? item.sessionInfo.avatar.mid.toInt()
              : null,
          isLive: item.sessionInfo.isLive,
        );
        return;
      }

      final panel = DesktopSidePanelScope.maybeOf(context);
      if (item.id.foldId.hasType()) {
        SessionPageType? sessionPageType = switch (item.id.foldId.type) {
          .SESSION_TYPE_UNKNOWN => .SESSION_PAGE_TYPE_UNKNOWN,
          .SESSION_TYPE_GROUP => .SESSION_PAGE_TYPE_GROUP,
          .SESSION_TYPE_GROUP_FOLD => .SESSION_PAGE_TYPE_GROUP,
          .SESSION_TYPE_UNFOLLOWED => .SESSION_PAGE_TYPE_UNFOLLOWED,
          .SESSION_TYPE_STRANGER => .SESSION_PAGE_TYPE_STRANGER,
          .SESSION_TYPE_DUSTBIN => .SESSION_PAGE_TYPE_DUSTBIN,
          .SESSION_TYPE_CUSTOMER_FOLD => .SESSION_PAGE_TYPE_CUSTOMER,
          .SESSION_TYPE_AI_FOLD => .SESSION_PAGE_TYPE_AI,
          .SESSION_TYPE_CUSTOMER_ACCOUNT => .SESSION_PAGE_TYPE_CUSTOMER,
          _ => null,
        };
        if (sessionPageType != null) {
          final page = WhisperSecPage(
            name: item.sessionInfo.sessionName,
            sessionPageType: sessionPageType,
          );
          if (panel != null) {
            panel.push<void>(
              (_) => page,
              name: '/whisperPanel/group/${sessionPageType.name}',
            );
          } else {
            Get.to(page);
          }
        } else {
          SmartDialog.showToast(item.id.foldId.type.name);
        }
        return;
      }

      if (item.id.hasSystemId()) {
        switch (item.id.systemId.type) {
          case .SESSION_TYPE_SYSTEM:
            if (panel != null) {
              panel.push<void>(
                (_) => const SysMsgPage(),
                name: '/whisperPanel/sysMsg',
              );
            } else {
              Get.toNamed('/sysMsg');
            }
          case .SESSION_TYPE_AI_FOLD:
          case .SESSION_TYPE_CUSTOMER_ACCOUNT:
          case .SESSION_TYPE_CUSTOMER_FOLD:
          case .SESSION_TYPE_DUSTBIN:
          case .SESSION_TYPE_GROUP:
          case .SESSION_TYPE_GROUP_FOLD:
          case .SESSION_TYPE_PRIVATE:
          case .SESSION_TYPE_STRANGER:
          case .SESSION_TYPE_UNFOLLOWED:
          case .SESSION_TYPE_UNKNOWN:
            SmartDialog.showToast(item.id.systemId.type.name);
        }
      }
    }

    Widget leading(double size) {
      final pendant = item.sessionInfo.avatar.fallbackLayers.layers
          .elementAtOrNull(1)
          ?.resource;
      final official = item
          .sessionInfo
          .avatar
          .fallbackLayers
          .layers
          .lastOrNull
          ?.resource
          .resImage
          .imageSrc;

      return GestureDetector(
        onTap: item.sessionInfo.avatar.hasMid()
            ? () => Get.toNamed('/member?mid=${item.sessionInfo.avatar.mid}')
            : null,
        child: PendantAvatar(
          avatar,
          size: size,
          badgeSize: 14,
          pendantImage: pendant?.resImage.imageSrc.remote.hasUrl() == true
              ? pendant!.resImage.imageSrc.remote.url
              : pendant?.resAnimation.webpSrc.remote.url,
          vipStatus: vipInfo?['status'],
          officialType: official?.hasLocalValue() == true
              ? switch (official!.localValue) {
                  3 => 0,
                  4 => 1,
                  _ => null,
                }
              : null,
        ),
      );
    }

    if (PlatformUtils.isMobile) {
      final l = context.l10n;
      final scheme = theme.colorScheme;
      final info = item.sessionInfo;
      final private = item.id.privateId.hasTalkerUid();
      final unread = sessionHasUnread(item);
      final SessionAction? read = private && unread
          ? (
              icon: Icons.mark_chat_read_rounded,
              label: l.inboxRead,
              color: const Color(0xff197760),
              invoke: () => _updateAck(context),
            )
          : null;
      final actions = <SessionAction>[
        (
          icon: item.isPinned
              ? Icons.push_pin_outlined
              : Icons.push_pin_rounded,
          label: item.isPinned ? l.commonUnpin : l.commonPin,
          color: const Color(0xff336bc9),
          invoke: () => onSetTop(item.isPinned, item.id),
        ),
        if (private) ...[
          (
            icon: item.isMuted
                ? Icons.notifications_active_rounded
                : Icons.notifications_off_rounded,
            label: item.isMuted ? l.inboxUnmute : l.inboxMute,
            color: const Color(0xff665997),
            invoke: () => onSetMute(item.isMuted, item.id.privateId.talkerUid),
          ),
          (
            icon: Icons.delete_outline_rounded,
            label: l.commonDelete,
            color: const Color(0xffc93846),
            invoke: () => showConfirmDialog(
              actionType: ConfirmAction.delete,
              context: context,
              title: Text(l.messagesDeleteConversationConfirm),
              onConfirm: () => onRemove(item.id.privateId.talkerUid.toInt()),
            ),
          ),
        ],
      ];
      return SwipeSession(
        key: ObjectKey(item),
        read: read,
        trailing: actions,
        child: Material(
          color: item.isPinned
              ? scheme.primary.withValues(alpha: .062)
              : scheme.surface,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPressStart: (details) =>
                showGlassMenu<VoidCallback>(
                  context: context,
                  position: PageUtils.menuPosition(details.globalPosition),
                  items: [
                    for (final action in [?read, ...actions])
                      PopupMenuItem<VoidCallback>(
                        value: action.invoke,
                        child: Row(
                          children: [
                            Icon(
                              action.icon,
                              size: 19,
                              color: action.icon == Icons.delete_outline_rounded
                                  ? scheme.error
                                  : null,
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                action == read
                                    ? l.messagesMarkAsRead
                                    : action.label,
                                style: TextStyle(
                                  color:
                                      action.icon ==
                                          Icons.delete_outline_rounded
                                      ? scheme.error
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ).then((callback) {
                  if (context.mounted) callback?.call();
                }),
            child: InkWell(
              onTap: open,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 17,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    leading(54),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Row(
                                  spacing: 4,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        info.sessionName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 16,
                                          color:
                                              vipInfo?['status'] != null &&
                                                  vipInfo!['status'] > 0 &&
                                                  vipInfo['type'] == 2
                                              ? scheme.vipColor
                                              : scheme.onSurface,
                                        ),
                                      ),
                                    ),
                                    if (info.isLive)
                                      Image.asset(
                                        Assets.livingRect,
                                        height: 14,
                                        cacheHeight: 14.cacheSize(context),
                                      ),
                                    if (info.userLabel.style.borderedLabel
                                        .hasText())
                                      Flexible(
                                        child: Text(
                                          info
                                              .userLabel
                                              .style
                                              .borderedLabel
                                              .text,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: scheme.primary,
                                          ),
                                        ),
                                      ),
                                    if (item.isMuted)
                                      Icon(
                                        Icons.notifications_off_rounded,
                                        size: 14,
                                        color: scheme.outline,
                                      ),
                                  ],
                                ),
                              ),
                              if (item.hasTimestamp())
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth:
                                        MediaQuery.sizeOf(context).width * .25,
                                  ),
                                  child: Text(
                                    DateFormatUtils.dateFormat(
                                      (item.timestamp ~/ 1000000).toInt(),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: unread && !item.isMuted
                                          ? scheme.primary
                                          : scheme.outline,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Row(
                            spacing: 6,
                            children: [
                              Expanded(
                                child: Text(
                                  item.msgSummary.rawMsg,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              if (item.isPinned)
                                Icon(
                                  Icons.push_pin_rounded,
                                  size: 15,
                                  color: scheme.outline,
                                ),
                              if (unread)
                                Badge(
                                  backgroundColor: item.isMuted
                                      ? scheme.outline
                                      : scheme.primary,
                                  textColor: item.isMuted
                                      ? scheme.surface
                                      : scheme.onPrimary,
                                  largeSize: 20,
                                  label:
                                      item.unread.style == .UNREAD_STYLE_NUMBER
                                      ? Text(
                                          item.unread.numberShow.isNotEmpty
                                              ? item.unread.numberShow
                                              : item.unread.number.toString(),
                                        )
                                      : null,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ListTile(
      safeArea: true,
      tileColor: item.isPinned
          ? theme.colorScheme.onInverseSurface.withValues(
              alpha: theme.isDark ? 0.4 : 0.8,
            )
          : null,
      onLongPress: () => showGlassDialog(
        context: context,
        builder: (_) => SimpleDialog(
          clipBehavior: .hardEdge,
          contentPadding: const .symmetric(vertical: 12),
          children: [
            DialogOption(
              onPressed: () {
                Get.back();
                onSetTop(item.isPinned, item.id);
              },
              child: Text(
                item.isPinned
                    ? context.l10n.commonUnpin
                    : context.l10n.commonPin,
              ),
            ),
            if (item.id.privateId.hasTalkerUid()) ...[
              if (kDebugMode || item.hasUnread())
                DialogOption(
                  onPressed: () {
                    Get.back();
                    _updateAck(context);
                  },
                  child: Text(context.l10n.messagesMarkAsRead),
                ),
              DialogOption(
                onPressed: () {
                  Get.back();
                  onSetMute(item.isMuted, item.id.privateId.talkerUid);
                },
                child: Text(
                  item.isMuted
                      ? context.l10n.messagesDisableDoNotDisturb
                      : context.l10n.messagesEnableDoNotDisturb,
                ),
              ),
              DialogOption(
                onPressed: () {
                  Get.back();
                  showConfirmDialog(
                    actionType: ConfirmAction.delete,
                    context: context,
                    title: Text(
                      context.l10n.messagesDeleteConversationConfirm,
                    ),
                    onConfirm: () =>
                        onRemove(item.id.privateId.talkerUid.toInt()),
                  );
                },
                child: Text(context.l10n.commonDelete),
              ),
            ],
          ],
        ),
      ),
      onSecondaryTapUp: PlatformUtils.isDesktop
          ? (details) => showGlassMenu(
              context: context,
              useRootNavigator: DesktopSidePanelScope.maybeOf(context) != null,
              position: PageUtils.menuPosition(details.globalPosition),
              items: <PopupMenuEntry<Never>>[
                PopupMenuItem(
                  height: 42,
                  onTap: () => onSetTop(item.isPinned, item.id),
                  child: Text(
                    item.isPinned
                        ? context.l10n.commonUnpin
                        : context.l10n.commonPin,
                  ),
                ),
                if (item.id.privateId.hasTalkerUid()) ...[
                  if (kDebugMode || item.hasUnread())
                    PopupMenuItem(
                      height: 42,
                      onTap: () => _updateAck(context),
                      child: Text(context.l10n.messagesMarkAsRead),
                    ),
                  // if (kDebugMode)
                  //   PopupMenuItem(
                  //     height: 42,
                  //     onTap: () {
                  //       item.unread = Unread(
                  //         style: .UNREAD_STYLE_NUMBER,
                  //         number: .ONE,
                  //       );
                  //       (context as Element).markNeedsBuild();
                  //     },
                  //     child: const Text('标为未读'),
                  //   ),
                  PopupMenuItem(
                    height: 42,
                    onTap: () =>
                        onSetMute(item.isMuted, item.id.privateId.talkerUid),
                    child: Text(
                      item.isMuted
                          ? context.l10n.messagesDisableDoNotDisturb
                          : context.l10n.messagesEnableDoNotDisturb,
                    ),
                  ),
                  const PopupMenuDivider(height: 10),
                  PopupMenuItem(
                    height: 42,
                    onTap: () => showConfirmDialog(
                      actionType: ConfirmAction.delete,
                      context: context,
                      title: Text(
                        context.l10n.messagesDeleteConversationConfirm,
                      ),
                      onConfirm: () =>
                          onRemove(item.id.privateId.talkerUid.toInt()),
                    ),
                    child: Text(
                      context.l10n.commonDelete,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                ],
              ],
            )
          : null,
      onTap: open,
      leading: leading(42),
      title: Row(
        spacing: 5,
        children: [
          Expanded(
            child: Row(
              spacing: 5,
              children: [
                Flexible(
                  child: Text(
                    item.sessionInfo.sessionName,
                    maxLines: 1,
                    overflow: .ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      color:
                          vipInfo?['status'] != null &&
                              vipInfo!['status'] > 0 &&
                              vipInfo['type'] == 2
                          ? theme.colorScheme.vipColor
                          : null,
                    ),
                  ),
                ),
                if (item.sessionInfo.userLabel.style.borderedLabel.hasText())
                  PBadge(
                    isStack: false,
                    type: .line_secondary,
                    size: .small,
                    fontSize: 10,
                    isBold: false,
                    text: item.sessionInfo.userLabel.style.borderedLabel.text,
                  ),
                if (item.sessionInfo.isLive)
                  Image.asset(
                    Assets.livingRect,
                    height: 15,
                    cacheHeight: 15.cacheSize(context),
                    filterQuality: .low,
                  ),
              ],
            ),
          ),
          if (item.hasTimestamp())
            Text(
              DateFormatUtils.dateFormat((item.timestamp ~/ 1000000).toInt()),
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.outline,
              ),
            ),
        ],
      ),
      subtitle: Row(
        children: [
          Expanded(
            child: Text(
              item.msgSummary.rawMsg,
              maxLines: 1,
              overflow: .ellipsis,
              style: theme.textTheme.labelMedium!.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
          if (item.isMuted)
            Icon(
              size: 16,
              Icons.notifications_off,
              color: theme.colorScheme.outline,
            )
          else if (item.hasUnread() && item.unread.style != .UNREAD_STYLE_NONE)
            Badge(
              label: item.unread.style == .UNREAD_STYLE_NUMBER
                  ? Text(item.unread.number.toString())
                  : null,
            ),
        ],
      ),
    );
  }
}

bool sessionHasUnread(Session item) =>
    item.hasUnread() && item.unread.style != .UNREAD_STYLE_NONE;
