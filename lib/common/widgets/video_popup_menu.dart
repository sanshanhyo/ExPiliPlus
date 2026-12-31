import 'package:yuri/services/lua/lua_context_actions.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/common/widgets/desktop_menu.dart';
import 'package:yuri/common/widgets/custom_icon.dart';
import 'package:yuri/common/widgets/desktop_motion_surface.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/http/video.dart';
import 'package:yuri/models/home/rcmd/result.dart';
import 'package:yuri/models/model_video.dart';
import 'package:yuri/models_new/space/space_archive/item.dart';
import 'package:yuri/pages/mine/controller.dart';
import 'package:yuri/pages/search/widgets/search_text.dart';
import 'package:yuri/pages/video/ai_conclusion/view.dart';
import 'package:yuri/pages/video/introduction/ugc/controller.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:yuri/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

class _VideoCustomAction {
  final String title;
  final Widget icon;
  final VoidCallback onTap;
  const _VideoCustomAction(this.title, this.icon, this.onTap);
}

class VideoPopupMenu extends StatelessWidget {
  final double? iconSize;
  final Color? iconColor;
  final double menuItemHeight;
  final BaseSimpleVideoItemModel videoItem;
  final VoidCallback? onRemove;
  final VoidCallback? onSaveCover;
  final String? videoLink;
  final GlobalKey<PopupMenuButtonState>? popupMenuKey;

  const VideoPopupMenu({
    super.key,
    required this.iconSize,
    this.iconColor,
    required this.videoItem,
    this.onRemove,
    this.onSaveCover,
    this.videoLink,
    this.popupMenuKey,
    this.menuItemHeight = 45,
  });

  static Future<void> showAtPointer(
    PopupMenuButtonState button,
    Offset pointer,
  ) async {
    final context = button.context;
    final items = button.widget.itemBuilder(context);
    if (items.isEmpty) return;
    await showGlassMenu(
      context: context,
      position: DesktopMenu.anchor(context, pointer),
      shape: DesktopMenu.shape,
      popUpAnimationStyle: desktopPopupAnimationStyle(context),
      items: items,
    );
  }

  static Future<void> showLinkMenu(
    BuildContext context, {
    required Offset position,
    required String link,
    VoidCallback? onSaveCover,
  }) async {
    await showGlassMenu<void>(
      context: context,
      popUpAnimationStyle: PlatformUtils.isDesktop
          ? desktopPopupAnimationStyle(context)
          : null,
      position: DesktopMenu.anchor(context, position),
      shape: PlatformUtils.isDesktop ? DesktopMenu.shape : null,
      items: [
        PopupMenuItem(
          onTap: () => Utils.copyText(link),
          height: PlatformUtils.isDesktop
              ? DesktopMenu.itemHeight
              : kMinInteractiveDimension,
          child: PlatformUtils.isDesktop
              ? DesktopMenu.label(
                  const Icon(Icons.link),
                  context.l10n.commonCopyLink,
                )
              : Text(context.l10n.commonCopyLink),
        ),
        if (onSaveCover != null)
          PopupMenuItem(
            onTap: onSaveCover,
            height: PlatformUtils.isDesktop
                ? DesktopMenu.itemHeight
                : kMinInteractiveDimension,
            child: PlatformUtils.isDesktop
                ? DesktopMenu.label(
                    const Icon(Icons.save_alt),
                    context.l10n.videoSaveCover,
                  )
                : Text(context.l10n.videoSaveCover),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return glassPopupButton(
      key: popupMenuKey,
      shape: PlatformUtils.isDesktop ? DesktopMenu.shape : null,
      popUpAnimationStyle: PlatformUtils.isDesktop
          ? desktopPopupAnimationStyle(context)
          : null,
      padding: EdgeInsets.zero,
      icon: Icon(
        Icons.more_vert_outlined,
        color: iconColor ?? Theme.of(context).colorScheme.outline,
        size: iconSize,
      ),
      position: PopupMenuPosition.under,
      itemBuilder: (context) =>
          [
                if (videoLink case final link?)
                  _VideoCustomAction(
                    context.l10n.commonCopyLink,
                    const Icon(Icons.link, size: 16),
                    () => Utils.copyText(link),
                  ),
                if (videoItem.bvid?.isNotEmpty == true) ...[
                  _VideoCustomAction(
                    videoItem.bvid!,
                    const Icon(CustomIcons.identifier_circle, size: 16),
                    () => Utils.copyText(videoItem.bvid!),
                  ),
                  if (Accounts.main.isLogin)
                    _VideoCustomAction(
                      context.l10n.mineWatchLater,
                      const Icon(MdiIcons.clockTimeEightOutline, size: 16),
                      () => UserHttp.toViewLater(bvid: videoItem.bvid),
                    ),
                  if (videoItem.cid != null && Pref.enableAi)
                    _VideoCustomAction(
                      context.l10n.videoAiSummary,
                      const Icon(CustomIcons.ai_circle, size: 16),
                      () async {
                        final res = await UgcIntroController.getAiConclusion(
                          videoItem.bvid!,
                          videoItem.cid!,
                          videoItem.owner.mid,
                        );
                        if (res != null && context.mounted) {
                          showGlassDialog(
                            context: context,
                            builder: (context) => Dialog(
                              child: Padding(
                                padding: const .symmetric(vertical: 14),
                                child: AiConclusionPanel.buildContent(
                                  context,
                                  Theme.of(context),
                                  res,
                                  tap: false,
                                ),
                              ),
                            ),
                          );
                        }
                      },
                    ),
                ],
                if (videoItem is! SpaceArchiveItem) ...[
                  _VideoCustomAction(
                    context.l10n.videoVisitUploader(videoItem.owner.name ?? ''),
                    const Icon(MdiIcons.accountCircleOutline, size: 16),
                    () => Get.toNamed('/member?mid=${videoItem.owner.mid}'),
                  ),
                  _VideoCustomAction(
                    context.l10n.videoNotInterested,
                    const Icon(MdiIcons.thumbDownOutline, size: 16),
                    () {
                      final rcmd = Accounts.get(.recommend);
                      if (rcmd.accessKey == null || rcmd.accessKey == "") {
                        SmartDialog.showToast(
                          rcmd.isLogin
                              ? context.l10n.accountSignInAgainRequired
                              : context.l10n.accountPleaseSignIn,
                        );
                        return;
                      }
                      if (videoItem case final RcmdVideoItemAppModel item) {
                        ThreePoint? tp = item.threePoint;
                        if (tp == null) {
                          SmartDialog.showToast(
                            context.l10n.commonDataUnavailable,
                          );
                          return;
                        }
                        if (tp.dislikeReasons == null && tp.feedbacks == null) {
                          SmartDialog.showToast(
                            context.l10n.commonDataUnavailable,
                          );
                          return;
                        }
                        Widget actionButton(Reason? r, Reason? f) {
                          return SearchText(
                            text:
                                r?.name ??
                                f?.name ??
                                context.l10n.commonUnknown,
                            onTap: (_) async {
                              Get.back();
                              SmartDialog.showLoading(
                                msg: context.l10n.commonSubmitting,
                              );
                              final res = await VideoHttp.feedDislike(
                                reasonId: r?.id,
                                feedbackId: f?.id,
                                id: item.param!,
                                goto: item.goto!,
                              );
                              SmartDialog.dismiss();
                              if (res.isSuccess) {
                                SmartDialog.showToast(
                                  r?.toast ?? f!.toast!,
                                );
                                onRemove?.call();
                              } else {
                                res.toast();
                              }
                            },
                          );
                        }

                        showGlassDialog(
                          context: context,
                          builder: (context) {
                            return SimpleDialog(
                              contentPadding: const .fromLTRB(24, 16, 24, 24),
                              children: [
                                if (tp.dislikeReasons != null) ...[
                                  Text(context.l10n.videoDoNotWantToSee),
                                  const SizedBox(height: 5),
                                  Wrap(
                                    spacing: 8.0,
                                    runSpacing: 8.0,
                                    children: tp.dislikeReasons!
                                        .map((item) => actionButton(item, null))
                                        .toList(),
                                  ),
                                ],
                                if (tp.feedbacks != null) ...[
                                  const SizedBox(height: 5),
                                  Text(context.l10n.commonFeedback),
                                  const SizedBox(height: 5),
                                  Wrap(
                                    spacing: 8.0,
                                    runSpacing: 8.0,
                                    children: tp.feedbacks!
                                        .map((item) => actionButton(null, item))
                                        .toList(),
                                  ),
                                ],
                                const Divider(),
                                Center(
                                  child: FilledButton.tonal(
                                    onPressed: () async {
                                      final l10n = context.l10n;
                                      SmartDialog.showLoading(
                                        msg: l10n.commonSubmitting,
                                      );
                                      final res =
                                          await VideoHttp.feedDislikeCancel(
                                            id: item.param!,
                                            goto: item.goto!,
                                          );
                                      SmartDialog.dismiss();
                                      SmartDialog.showToast(
                                        res.isSuccess
                                            ? l10n.commonSucceeded
                                            : res.toString(),
                                      );
                                      Get.back();
                                    },
                                    style: FilledButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    child: Text(context.l10n.commonUndo),
                                  ),
                                ),
                              ],
                            );
                          },
                        );
                      } else {
                        showGlassDialog(
                          context: context,
                          builder: (context) => SimpleDialog(
                            contentPadding: const .all(24),
                            children: [
                              Center(
                                child: Text(
                                  context.l10n.videoWebFineSelectionUnsupported,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Wrap(
                                spacing: 5.0,
                                runSpacing: 2.0,
                                alignment: .center,
                                children: [
                                  FilledButton.tonal(
                                    onPressed: () async {
                                      final l10n = context.l10n;
                                      Get.back();
                                      SmartDialog.showLoading(
                                        msg: l10n.commonSubmitting,
                                      );
                                      final res = await VideoHttp.dislikeVideo(
                                        bvid: videoItem.bvid!,
                                        type: true,
                                      );
                                      SmartDialog.dismiss();
                                      if (res.isSuccess) {
                                        SmartDialog.showToast(
                                          l10n.replyDislikeSucceeded,
                                        );
                                        onRemove?.call();
                                      } else {
                                        res.toast();
                                      }
                                    },
                                    style: FilledButton.styleFrom(
                                      visualDensity: .compact,
                                    ),
                                    child: Text(context.l10n.commonDislike),
                                  ),
                                  FilledButton.tonal(
                                    onPressed: () async {
                                      final l10n = context.l10n;
                                      Get.back();
                                      SmartDialog.showLoading(
                                        msg: l10n.commonSubmitting,
                                      );
                                      final res = await VideoHttp.dislikeVideo(
                                        bvid: videoItem.bvid!,
                                        type: false,
                                      );
                                      SmartDialog.dismiss();
                                      SmartDialog.showToast(
                                        res.isSuccess
                                            ? l10n.replyRemoveDislikeSucceeded
                                            : res.toString(),
                                      );
                                    },
                                    style: FilledButton.styleFrom(
                                      visualDensity: .compact,
                                    ),
                                    child: Text(context.l10n.commonUndo),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }
                    },
                  ),
                  _VideoCustomAction(
                    context.l10n.videoBlockUploader(
                      videoItem.owner.name ?? '',
                    ),
                    const Icon(MdiIcons.cancel, size: 16),
                    () => showGlassDialog(
                      context: context,
                      builder: (context) {
                        return AlertDialog(
                          title: Text(context.l10n.commonNotice),
                          content: Text(
                            context.l10n.videoConfirmBlockUploader(
                              videoItem.owner.name ?? '',
                              videoItem.owner.mid.toString(),
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () {
                                Get.back();
                                Pref.setBlackMid(videoItem.owner.mid!);
                                onRemove?.call();
                              },
                              child: const Text('本地屏蔽'),
                            ),
                            TextButton(
                              onPressed: Get.back,
                              child: Text(
                                context.l10n.commonCancel,
                                style: TextStyle(
                                  color: ColorScheme.of(context).outline,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () async {
                                Get.back();
                                final res = await VideoHttp.relationMod(
                                  mid: videoItem.owner.mid!,
                                  act: 5,
                                  reSrc: 11,
                                );
                                if (res.isSuccess) {
                                  onRemove?.call();
                                } else {
                                  res.toast();
                                }
                              },
                              child: Text(context.l10n.commonConfirm),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
                for (final action in LuaContextAction.video(videoItem))
                  _VideoCustomAction(
                    action.name,
                    const Icon(Icons.code_rounded, size: 16),
                    action.invoke,
                  ),
                if (onSaveCover != null)
                  _VideoCustomAction(
                    context.l10n.videoSaveCover,
                    const Icon(Icons.image_outlined, size: 16),
                    onSaveCover!,
                  ),
                _VideoCustomAction(
                  MineController.anonymity.value
                      ? context.l10n.mineExitIncognito
                      : context.l10n.mineEnterIncognito,
                  MineController.anonymity.value
                      ? const Icon(MdiIcons.incognitoOff, size: 16)
                      : const Icon(MdiIcons.incognito, size: 16),
                  MineController.onChangeAnonymity,
                ),
              ]
              .map(
                (e) => PopupMenuItem(
                  height: PlatformUtils.isDesktop
                      ? DesktopMenu.itemHeight
                      : menuItemHeight,
                  onTap: e.onTap,
                  child: PlatformUtils.isDesktop
                      ? DesktopMenu.label(e.icon, e.title)
                      : Row(
                          children: [
                            e.icon,
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                e.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                ),
              )
              .toList(),
    );
  }
}
