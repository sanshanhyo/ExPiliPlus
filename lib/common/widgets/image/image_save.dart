import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:yuri/common/widgets/visual_effects.dart';
import 'package:yuri/common/widgets/glass_surface.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/button/icon_button.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/selection_text.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/feed_back.dart';
import 'package:yuri/utils/image_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

void showPgcCover({
  required String? title,
  required String? cover,
  dynamic aid,
  String? bvid,
}) => imageSaveDialog(
  title: title,
  cover: cover,
  aid: aid,
  bvid: bvid,
  aspectRatio: Style.aspectRatio3x4,
);

/// Reserve space for the action row and constrain tall posters on short screens.
double previewCoverWidth(
  Size viewport,
  EdgeInsets padding,
  double aspectRatio,
) {
  final available =
      math.min(
        viewport.shortestSide,
        viewport.width - padding.horizontal,
      ) -
      2 * Style.safeSpace;
  final height = viewport.height - padding.vertical - 80;
  // Keep all three actions accessible even in a short landscape window.
  return math
      .min(available, math.max(164.0, height * aspectRatio))
      .clamp(1.0, double.infinity);
}

void imageSaveDialog({
  BuildContext? origin,
  required String? title,
  required String? cover,
  dynamic aid,
  String? bvid,
  double aspectRatio = Style.aspectRatio16x9,
}) {
  final mobilePreview = PlatformUtils.isMobile && origin != null;
  final source = mobilePreview ? origin.findRenderObject() as RenderBox? : null;
  final center = source != null && source.hasSize
      ? source.localToGlobal(source.size.center(Offset.zero))
      : null;
  if (mobilePreview) feedBack(HapticFeedback.selectionClick);
  SmartDialog.show(
    animationType: SmartAnimationType.centerScale_otherSlide,
    useAnimation:
        MediaQuery.maybeDisableAnimationsOf(origin ?? Get.context!) == true
        ? false
        : null,
    builder: (context) {
      const iconSize = 20.0;
      final theme = Theme.of(context);
      final viewport = MediaQuery.sizeOf(context);
      final padding = MediaQuery.paddingOf(context);
      final imgWidth = previewCoverWidth(viewport, padding, aspectRatio);
      final pane = Container(
        width: imgWidth,
        margin: const .symmetric(horizontal: Style.safeSpace),
        child: GlassSurface(
          radius: 22,
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    GestureDetector(
                      onTap: SmartDialog.dismiss,
                      child: NetworkImgLayer(
                        src: cover,
                        quality: 100,
                        width: imgWidth,
                        height: imgWidth / aspectRatio,
                        borderRadius: const .vertical(top: Style.imgRadius),
                      ),
                    ),
                    Positioned(
                      right: 8,
                      top: 8,
                      width: 30,
                      height: 30,
                      child: IconButton(
                        tooltip: context.l10n.commonClose,
                        style: IconButton.styleFrom(
                          padding: .zero,
                          backgroundColor: Colors.black.withValues(alpha: 0.3),
                        ),
                        onPressed: SmartDialog.dismiss,
                        icon: const Icon(
                          Icons.close,
                          size: 18,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  child: Row(
                    children: [
                      if (title != null)
                        Expanded(
                          child: SelectionText(
                            title,
                            style: theme.textTheme.titleSmall,
                          ),
                        )
                      else
                        const Spacer(),
                      if (aid != null || bvid != null)
                        iconButton(
                          iconSize: iconSize,
                          tooltip: context.l10n.mineWatchLater,
                          onPressed: () => {
                            SmartDialog.dismiss(),
                            UserHttp.toViewLater(aid: aid, bvid: bvid),
                          },
                          icon: const Icon(Icons.watch_later_outlined),
                        ),
                      if (cover != null && cover.isNotEmpty) ...[
                        if (PlatformUtils.isMobile)
                          iconButton(
                            iconSize: iconSize,
                            tooltip: context.l10n.commonShare,
                            onPressed: () {
                              SmartDialog.dismiss();
                              ImageUtils.onShareImg(cover);
                            },
                            icon: const Icon(Icons.share),
                          )
                        else
                          iconButton(
                            iconSize: iconSize,
                            tooltip: context.l10n.commonCopyLink,
                            onPressed: () {
                              SmartDialog.dismiss();
                              Utils.copyText(cover);
                            },
                            icon: const Icon(Icons.copy),
                          ),
                        iconButton(
                          iconSize: iconSize,
                          tooltip: context.l10n.videoSaveCover,
                          onPressed: () async {
                            bool saveStatus = await ImageUtils.downloadImg([
                              cover,
                            ]);
                            if (saveStatus) {
                              SmartDialog.dismiss();
                            }
                          },
                          icon: const Icon(Icons.download),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      final content = SafeArea(child: SingleChildScrollView(child: pane));
      if (!mobilePreview) return content;
      final effects = VisualEffects.of(context);
      final anchor = center == null
          ? Alignment.center
          : Alignment(
              (center.dx / viewport.width * 2 - 1).clamp(-1.0, 1.0),
              (center.dy / viewport.height * 2 - 1).clamp(-1.0, 1.0),
            );
      return Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: SmartDialog.dismiss,
              child: BackdropFilter(
                enabled: effects.blur && !MediaQuery.highContrastOf(context),
                filter: ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7),
                child: const SizedBox.expand(),
              ),
            ),
          ),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : effects.duration(230),
            curve: Curves.easeOutCubic,
            builder: (_, t, child) => Transform.translate(
              offset: center == null
                  ? Offset.zero
                  : (center - viewport.center(Offset.zero)) * (1 - t),
              child: Transform.scale(
                scale: .72 + .28 * t,
                alignment: anchor,
                child: child,
              ),
            ),
            child: content,
          ),
        ],
      );
    },
  );
}
