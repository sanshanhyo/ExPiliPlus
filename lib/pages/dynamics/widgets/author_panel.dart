import 'package:ex_piliplus/common/widgets/glass_routes.dart';

import 'dart:math';

import 'package:ex_piliplus/common/assets.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/common/widgets/dialog/report.dart';
import 'package:ex_piliplus/common/widgets/pendant_avatar.dart';
import 'package:ex_piliplus/common/widgets/translucent_row.dart';
import 'package:ex_piliplus/http/constants.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/reply.dart';
import 'package:ex_piliplus/http/user.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/pages/dynamics/controller.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/desktop_author_hover_card.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/bili_utils.dart';
import 'package:ex_piliplus/utils/color_utils.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/localized_server_text.dart';
import 'package:ex_piliplus/utils/extension/num_ext.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/feed_back.dart';
import 'package:ex_piliplus/utils/image_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/request_utils.dart';
import 'package:ex_piliplus/utils/share_utils.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/utils.dart';

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class AuthorPanel extends StatelessWidget {
  final DynamicItemModel item;
  final ValueChanged<DynamicItemModel> onSave;
  final bool isSave;
  final bool compact;
  final bool narrow;
  final bool timeline;
  final bool isDetail;
  final ValueChanged<Object>? onRemove;
  final void Function(bool isTop, Object dynId)? onSetTop;
  final VoidCallback? onBlock;
  final Future<LoadingState> Function(bool isPrivate, Object dynId)?
  onSetPubSetting;
  final VoidCallback? onEdit;
  final ValueChanged<int>? onSetReplySubject;

  const AuthorPanel({
    super.key,
    required this.item,
    required this.onSave,
    this.isDetail = false,
    this.compact = false,
    this.narrow = false,
    this.timeline = false,
    this.onRemove,
    this.isSave = false,
    this.onSetTop,
    this.onBlock,
    this.onSetPubSetting,
    this.onEdit,
    this.onSetReplySubject,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mobile = PlatformUtils.isMobile && !isSave;
    final moduleAuthor = item.modules.moduleAuthor!;
    final pubTime = moduleAuthor.pubTs != null
        ? isSave
              ? DateFormatUtils.format(
                  moduleAuthor.pubTs,
                  format: DateFormatUtils.longFormatDs,
                )
              : DateFormatUtils.dateFormat(moduleAuthor.pubTs)
        : moduleAuthor.pubTime;
    Widget? pubTs;
    if (pubTime != null) {
      pubTs = Text(
        '$pubTime${!compact && !narrow && moduleAuthor.pubAction != null ? ' ${context.l10n.localizedDynamicAction(moduleAuthor.pubAction!)}' : ''}',
        maxLines: compact || mobile ? 1 : null,
        overflow: compact || mobile ? TextOverflow.ellipsis : null,
        style: TextStyle(
          color: timeline
              ? theme.colorScheme.onSurfaceVariant
              : theme.colorScheme.outline,
          fontSize: mobile
              ? (narrow ? 11 : 12)
              : theme.textTheme.labelSmall!.fontSize,
        ),
      );
      if (moduleAuthor.badgeText case final badgeText?
          when !compact && !narrow) {
        pubTs = Row(
          mainAxisSize: .min,
          spacing: 5,
          children: [
            Flexible(child: pubTs),
            Text(
              context.l10n.localizedDynamicAction(badgeText),
              style: TextStyle(
                color: theme.colorScheme.secondary,
                fontSize: theme.textTheme.labelSmall!.fontSize,
              ),
            ),
          ],
        );
      }
    }
    Widget avatar = PendantAvatar(
      size: timeline
          ? 36
          : narrow
          ? 28
          : compact
          ? 32
          : mobile
          ? 38
          : 40,
      moduleAuthor.face,
      pendantImage: compact || narrow || timeline
          ? null
          : moduleAuthor.pendant?.image,
    );
    final authorMid = moduleAuthor.mid;
    if (compact &&
        !isSave &&
        moduleAuthor.type == 'AUTHOR_TYPE_NORMAL' &&
        authorMid != null &&
        authorMid > 0) {
      avatar = DesktopAuthorHoverCard(
        key: ValueKey((Accounts.main.mid, authorMid)),
        mid: authorMid,
        name: moduleAuthor.name ?? '$authorMid',
        face: moduleAuthor.face,
        child: avatar,
      );
    }
    final children = [
      avatar,
      Flexible(
        child: Column(
          crossAxisAlignment: .start,
          children: [
            Text(
              moduleAuthor.name!,
              maxLines: 1,
              overflow: .ellipsis,
              style: TextStyle(
                color:
                    moduleAuthor.vip != null &&
                        moduleAuthor.vip!.status > 0 &&
                        moduleAuthor.vip!.type == 2
                    ? theme.colorScheme.vipColor
                    : theme.colorScheme.onSurface,
                fontSize: mobile
                    ? (narrow ? 13 : 15)
                    : theme.textTheme.titleSmall!.fontSize,
                fontWeight: mobile ? FontWeight.w600 : null,
              ),
            ),
            ?pubTs,
          ],
        ),
      ),
    ];
    Widget header;
    if (moduleAuthor.type == 'AUTHOR_TYPE_NORMAL') {
      header = GestureDetector(
        onTap: () => {
          feedBack(),
          Get.toNamed('/member?mid=${moduleAuthor.mid}'),
        },
        child: TranslucentRow(
          spacing: narrow ? 6 : 10,
          extraWidth: 50,
          children: children,
        ),
      );
    } else {
      header = Row(spacing: narrow ? 6 : 10, children: children);
    }
    Widget? moreBtn = isSave
        ? null
        : SizedBox(
            width: mobile && !narrow ? 40 : 32,
            height: mobile ? 40 : 32,
            child: IconButton(
              tooltip: context.l10n.feedMoreActions,
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(EdgeInsets.zero),
              ),
              onPressed: () => morePanel(context),
              icon: mobile
                  ? Icon(
                      Icons.more_horiz_rounded,
                      size: 21,
                      color: theme.colorScheme.onSurfaceVariant,
                    )
                  : const Icon(Icons.more_vert_outlined, size: 18),
            ),
          );
    final moduleTagText = !isDetail ? item.modules.moduleTag?.text : null;
    if (moduleTagText != null && !narrow) {
      header = Row(
        children: [
          Expanded(child: header),
          Container(
            padding: const .symmetric(horizontal: 4, vertical: 2),
            decoration: BoxDecoration(
              borderRadius: const .all(.circular(4)),
              border: .all(width: 1.25, color: theme.colorScheme.primary),
            ),
            child: Text(
              context.l10n.localizedDynamicAction(moduleTagText),
              style: TextStyle(
                height: 1,
                fontSize: 12,
                color: theme.colorScheme.primary,
              ),
              strutStyle: const StrutStyle(height: 1, leading: 0, fontSize: 12),
            ),
          ),
          ?moreBtn,
        ],
      );
    } else if (!compact &&
        !narrow &&
        !timeline &&
        moduleAuthor.decorate != null) {
      const height = 32.0;
      header = Stack(
        clipBehavior: .none,
        children: [
          Positioned(
            top: 0,
            right: 0,
            bottom: 0,
            child: Center(
              child: CachedNetworkImage(
                height: height,
                memCacheHeight: height.cacheSize(context),
                imageUrl: ImageUtils.safeThumbnailUrl(
                  moduleAuthor.decorate!.cardUrl,
                ),
                placeholder: (_, _) => const SizedBox.shrink(),
              ),
            ),
          ),
          if (moduleAuthor.decorate!.fan?.numStr?.isNotEmpty == true)
            Positioned(
              top: 0,
              bottom: 0,
              right: height,
              child: Center(
                child: Text(
                  moduleAuthor.decorate!.fan!.numStr!.toString(),
                  style: TextStyle(
                    height: 1,
                    fontSize: 11,
                    fontFamily: Assets.digitalNum,
                    color: ColourUtils.parseColor(
                      moduleAuthor.decorate!.fan!.color!,
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const .only(right: 80),
            child: header,
          ),
        ],
      );
      if (moreBtn != null) {
        header = Row(
          children: [
            Expanded(child: header),
            moreBtn,
          ],
        );
      }
    } else if (moreBtn != null) {
      header = Row(
        children: [
          Expanded(child: header),
          moreBtn,
        ],
      );
    }
    return header;
  }

  void morePanel(BuildContext context) {
    String? bvid;
    try {
      String? getBvid(String? type, DynamicMajorModel? major) => switch (type) {
        'DYNAMIC_TYPE_AV' => major?.archive?.bvid,
        'DYNAMIC_TYPE_UGC_SEASON' => major?.ugcSeason?.bvid,
        _ => null,
      };
      bvid = getBvid(item.type, item.modules.moduleDynamic?.major);
      if (bvid == null && item.orig != null) {
        bvid = getBvid(
          item.orig!.type,
          item.orig!.modules.moduleDynamic?.major,
        );
      }
    } catch (_) {}
    final commentType = item.basic?.commentType;
    final commentId = item.basic?.commentIdStr;

    final moduleAuthor = item.modules.moduleAuthor!;
    final mid = moduleAuthor.mid;
    final dynamicsController = Get.isRegistered<DynamicsController>()
        ? Get.find<DynamicsController>()
        : null;
    final isAuthorPermanentlyBlocked =
        mid != null && Pref.dynamicBannedMids.contains(mid);
    final permanentBlockEnabled = Pref.enablePermanentDynamicBlock;

    showGlassSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxWidth: min(640, MediaQuery.shortestSideOf(context)),
      ),
      builder: (context1) {
        final theme = Theme.of(context);
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewPaddingOf(context1).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: Get.back,
                borderRadius: Style.bottomSheetRadius,
                child: SizedBox(
                  height: 35,
                  child: Center(
                    child: Container(
                      width: 32,
                      height: 3,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.outline,
                        borderRadius: const .all(.circular(1.5)),
                      ),
                    ),
                  ),
                ),
              ),
              if (bvid != null)
                ListTile(
                  onTap: () {
                    Get.back();
                    UserHttp.toViewLater(bvid: bvid);
                  },
                  minLeadingWidth: 0,
                  leading: const Icon(Icons.watch_later_outlined, size: 19),
                  title: Text(
                    context.l10n.feedWatchLater,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ListTile(
                onTap: () {
                  Get.back();
                  onSave(item);
                },
                minLeadingWidth: 0,
                leading: const Icon(Icons.save_alt, size: 19),
                title: Text(
                  context.l10n.feedSavePost,
                  style: theme.textTheme.titleSmall!,
                ),
              ),
              ListTile(
                title: Text(
                  PlatformUtils.isDesktop
                      ? context.l10n.commonCopyLink
                      : context.l10n.feedSharePost,
                  style: theme.textTheme.titleSmall,
                ),
                leading: Icon(
                  PlatformUtils.isDesktop ? Icons.link : Icons.share_outlined,
                  size: 19,
                ),
                onTap: () {
                  Get.back();
                  final link =
                      '${HttpString.dynamicShareBaseUrl}/${item.idStr}';
                  if (PlatformUtils.isDesktop) {
                    Utils.copyText(link);
                  } else {
                    ShareUtils.shareText(link);
                  }
                },
                minLeadingWidth: 0,
              ),
              if (BiliUtils.isDynOrArticle(commentType) &&
                  item.modules.moduleDynamic?.major?.blocked == null)
                ListTile(
                  title: Text(
                    context.l10n.feedShareToMessages,
                    style: theme.textTheme.titleSmall,
                  ),
                  leading: const Icon(Icons.forward_to_inbox, size: 19),
                  onTap: () {
                    Get.back();
                    try {
                      final isDyn = commentType == 17;
                      final id = isDyn ? item.idStr : item.basic!.ridStr!;
                      final source = switch (commentType) {
                        11 => 2,
                        12 => 6,
                        17 => 11,
                        _ => throw UnsupportedError(commentType.toString()),
                      };
                      final moduleDynamic = item.modules.moduleDynamic!;
                      final title =
                          moduleDynamic.desc?.text ??
                          moduleDynamic.major!.opus!.summary!.text!;
                      final thumb = isDyn
                          ? moduleAuthor.face
                          : moduleDynamic.major?.opus?.pics?.firstOrNull?.url;
                      PageUtils.pmShare(
                        context,
                        content: {
                          "id": id,
                          "title": title,
                          "headline": "",
                          "source": source,
                          if (thumb?.isNotEmpty == true) "thumb": thumb,
                          "author": moduleAuthor.name,
                          "author_id": moduleAuthor.mid.toString(),
                        },
                      );
                    } catch (e) {
                      SmartDialog.showToast(e.toString());
                    }
                  },
                  minLeadingWidth: 0,
                ),
              if (mid != null)
                ListTile(
                  title: Text(
                    context.l10n.feedTemporarilyBlock(
                      moduleAuthor.name ?? '',
                    ),
                    style: theme.textTheme.titleSmall,
                  ),
                  leading: const Icon(
                    Icons.visibility_off_outlined,
                    size: 19,
                  ),
                  onTap: () {
                    Get.back();
                    dynamicsController?.blockAuthorTemporarily(mid);
                    onBlock?.call();
                    SmartDialog.showToast(
                      context.l10n.feedTemporarilyBlocked(
                        moduleAuthor.name ?? '',
                        mid.toString(),
                      ),
                    );
                  },
                  minLeadingWidth: 0,
                ),
              if (mid != null && permanentBlockEnabled)
                ListTile(
                  title: Text(
                    isAuthorPermanentlyBlocked
                        ? context.l10n.feedUnblockAuthorPosts(
                            moduleAuthor.name ?? '',
                          )
                        : context.l10n.feedPermanentlyBlockAuthorPosts(
                            moduleAuthor.name ?? '',
                          ),
                    style: theme.textTheme.titleSmall,
                  ),
                  leading: Icon(
                    isAuthorPermanentlyBlocked
                        ? Icons.visibility_outlined
                        : Icons.block_outlined,
                    size: 19,
                  ),
                  onTap: () async {
                    Get.back();
                    final successMessage = isAuthorPermanentlyBlocked
                        ? context.l10n.feedAuthorPostsUnblocked(
                            moduleAuthor.name ?? '',
                          )
                        : context.l10n.feedAuthorPostsPermanentlyBlocked(
                            moduleAuthor.name ?? '',
                            mid.toString(),
                          );
                    try {
                      if (dynamicsController != null) {
                        await dynamicsController.setAuthorPermanentlyBlocked(
                          mid,
                          !isAuthorPermanentlyBlocked,
                          name: moduleAuthor.name ?? '',
                          face: moduleAuthor.face,
                        );
                      } else {
                        await Pref.setDynamicAuthorPermanentlyBlocked(
                          mid,
                          !isAuthorPermanentlyBlocked,
                          name: moduleAuthor.name ?? '',
                          face: moduleAuthor.face,
                        );
                      }
                      if (!isAuthorPermanentlyBlocked) {
                        onBlock?.call();
                      }
                      dynamicsController?.reloadDynamicTabs();
                      SmartDialog.showToast(successMessage);
                    } catch (e) {
                      SmartDialog.showToast(e.toString());
                    }
                  },
                  minLeadingWidth: 0,
                ),
              if (kDebugMode || moduleAuthor.mid == Accounts.main.mid) ...[
                ListTile(
                  onTap: () {
                    Get.back();
                    RequestUtils.checkCreatedDyn(
                      id: item.idStr,
                      isManual: true,
                    );
                  },
                  minLeadingWidth: 0,
                  leading: const Icon(CustomIcons.shield_published, size: 19),
                  title: Text(
                    context.l10n.feedCheckPost,
                    style: theme.textTheme.titleSmall!,
                  ),
                ),
                if (onSetTop != null)
                  ListTile(
                    onTap: () {
                      Get.back();
                      onSetTop!(moduleAuthor.isTop ?? false, item.idStr);
                    },
                    minLeadingWidth: 0,
                    leading: const Icon(Icons.vertical_align_top, size: 19),
                    title: Text(
                      moduleAuthor.isTop == true
                          ? context.l10n.feedUnpinPost
                          : context.l10n.feedPinPost,
                      style: theme.textTheme.titleSmall!,
                    ),
                  ),
                if (onSetReplySubject != null &&
                    commentType != null &&
                    commentId != null)
                  ListTile(
                    onTap: () async {
                      Get.back();
                      final res = await ReplyHttp.replyInteraction(
                        oid: commentId,
                        type: commentType,
                      );
                      if (res case Success(:final response)) {
                        if (context.mounted) {
                          showGlassDialog(
                            context: context,
                            builder: (context) {
                              final selection = response.upReplySelection;
                              final enableSelection = selection.status == 1;

                              final reply = response.upReply;
                              final enableReply = reply.status == 1;

                              return SimpleDialog(
                                clipBehavior: .hardEdge,
                                contentPadding: const .symmetric(vertical: 12),
                                children: [
                                  ListTile(
                                    dense: true,
                                    enabled: selection.canModify,
                                    title: Text(
                                      enableSelection
                                          ? context
                                                .l10n
                                                .feedDisableFeaturedComments
                                          : context
                                                .l10n
                                                .feedEnableFeaturedComments,
                                      style: const TextStyle(fontSize: 14),
                                    ),
                                    onTap: () {
                                      Get.back();
                                      onSetReplySubject!(
                                        enableSelection ? 2 : 1,
                                      );
                                    },
                                  ),
                                  ListTile(
                                    dense: true,
                                    enabled: reply.canModify,
                                    title: Text(
                                      enableReply
                                          ? context.l10n.feedDisableComments
                                          : context.l10n.feedRestoreComments,
                                      style: const TextStyle(fontSize: 14),
                                    ),
                                    onTap: () {
                                      Get.back();
                                      onSetReplySubject!(enableReply ? 3 : 4);
                                    },
                                  ),
                                ],
                              );
                            },
                          );
                        }
                      } else {
                        res.toast();
                      }
                    },
                    minLeadingWidth: 0,
                    leading: const Icon(
                      Icons.mark_unread_chat_alt_outlined,
                      size: 19,
                    ),
                    title: Text(
                      context.l10n.feedInteractionSettings,
                      style: theme.textTheme.titleSmall!,
                    ),
                  ),
                if (onSetPubSetting != null)
                  ListTile(
                    onTap: () {
                      Get.back();

                      final isPrivate = moduleAuthor.badgeText != null;
                      Future<void> onTap() async {
                        Get.back();
                        if ((await onSetPubSetting!(
                          isPrivate,
                          item.idStr,
                        )).isSuccess) {
                          if (context.mounted) {
                            (context as Element).markNeedsBuild();
                          }
                        }
                      }

                      showGlassDialog(
                        context: context,
                        builder: (context) => SimpleDialog(
                          clipBehavior: Clip.hardEdge,
                          contentPadding: const .symmetric(vertical: 12),
                          children: [
                            ListTile(
                              dense: true,
                              enabled: isPrivate,
                              title: Text(
                                context.l10n.feedVisibleToEveryone,
                                style: const TextStyle(fontSize: 14),
                              ),
                              onTap: onTap,
                            ),
                            ListTile(
                              dense: true,
                              enabled: !isPrivate,
                              title: Text(
                                context.l10n.feedVisibleOnlyToMe,
                                style: const TextStyle(fontSize: 14),
                              ),
                              onTap: onTap,
                            ),
                          ],
                        ),
                      );
                    },
                    minLeadingWidth: 0,
                    leading: const Icon(Icons.visibility, size: 19),
                    title: Text(
                      context.l10n.feedVisibility,
                      style: theme.textTheme.titleSmall!,
                    ),
                  ),
                if (onEdit != null)
                  ListTile(
                    onTap: () {
                      Get.back();
                      onEdit!();
                    },
                    minLeadingWidth: 0,
                    leading: const Icon(Icons.edit_note, size: 19),
                    title: Text(
                      context.l10n.feedEditPost,
                      style: theme.textTheme.titleSmall!,
                    ),
                  ),
                if (onRemove != null)
                  ListTile(
                    onTap: () {
                      Get.back();
                      showGlassDialog(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text(context.l10n.feedConfirmDeletePost),
                          actions: [
                            TextButton(
                              onPressed: Get.back,
                              child: Text(
                                context.l10n.commonCancel,
                                style: TextStyle(
                                  color: theme.colorScheme.outline,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                Get.back();
                                onRemove!(item.idStr);
                              },
                              child: Text(context.l10n.commonConfirm),
                            ),
                          ],
                        ),
                      );
                    },
                    minLeadingWidth: 0,
                    leading: Icon(
                      Icons.delete_outline,
                      color: theme.colorScheme.error,
                      size: 19,
                    ),
                    title: Text(
                      context.l10n.commonDelete,
                      style: theme.textTheme.titleSmall!.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
              ],
              if (!Accounts.main.isLogin)
                ListTile(
                  title: Text(
                    context.l10n.commonBlock,
                    style: TextStyle(
                      fontSize: 14,
                      color: theme.colorScheme.error,
                    ),
                  ),
                  leading: Icon(
                    Icons.error_outline_outlined,
                    size: 19,
                    color: theme.colorScheme.error,
                  ),
                  onTap: () {
                    Get.back();
                    Pref.setBlackMid(moduleAuthor.mid!);
                    SmartDialog.showToast(context.l10n.commonBlockSucceeded);
                  },
                  minLeadingWidth: 0,
                )
              else
                ListTile(
                  title: Text(
                    context.l10n.commonReport,
                    style: theme.textTheme.titleSmall!.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                  leading: Icon(
                    Icons.error_outline_outlined,
                    size: 19,
                    color: theme.colorScheme.error,
                  ),
                  onTap: () {
                    Get.back();
                    autoWrapReportDialog(
                      context,
                      mid: () => moduleAuthor.mid!,
                      ReportOptions.dynamicReport,
                      (reasonType, reasonDesc, banUid) {
                        if (banUid) {
                          VideoHttp.relationMod(
                            mid: moduleAuthor.mid!,
                            act: 5,
                            reSrc: 11,
                          );
                        }
                        return UserHttp.dynamicReport(
                          mid: moduleAuthor.mid!,
                          dynId: item.idStr,
                          reasonType: reasonType,
                          reasonDesc: reasonDesc,
                        );
                      },
                    );
                  },
                  minLeadingWidth: 0,
                ),
              const Divider(thickness: 0.1, height: 1),
              ListTile(
                onTap: Get.back,
                minLeadingWidth: 0,
                dense: true,
                title: Text(
                  context.l10n.commonCancel,
                  style: TextStyle(color: theme.colorScheme.outline),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
