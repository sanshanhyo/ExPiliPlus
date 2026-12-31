import 'package:yuri/services/lua/lua_context_actions.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/pages/video/reply/widgets/desktop_reply_menu.dart';
import 'package:yuri/pages/video/reply/widgets/desktop_reply_selection.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/pages/video/reply/widgets/comment_plus_one_button.dart';
import 'package:yuri/pages/video/reply/widgets/ojinjinnet_score_dialog.dart';
import 'package:yuri/services/ojinjinnet_nano_model.dart';
import 'package:yuri/services/ai_comment_filter_settings.dart';
import 'package:yuri/pages/video/reply/widgets/followed_uploader_comment_filter.dart';
import 'package:yuri/services/followed_uploader_comment_settings.dart';
import 'package:yuri/models/common/comment_plus_one_request.dart';
import 'package:yuri/common/widgets/selection_text.dart';
import 'package:yuri/services/lua/lua_content.dart';
import 'package:yuri/common/widgets/emote_span.dart';

import 'dart:math';

import 'package:yuri/common/assets.dart';
import 'package:yuri/common/constants.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/badge.dart';
import 'package:yuri/common/widgets/custom_icon.dart';
import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/common/widgets/dialog/report.dart';
import 'package:yuri/common/widgets/emote_tooltip.dart';
import 'package:yuri/common/widgets/gesture/tap_gesture_recognizer.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/image_grid/image_grid_view.dart';
import 'package:yuri/common/widgets/pendant_avatar.dart';
import 'package:yuri/common/widgets/text_ellipsis/text_ellipsis.dart';
import 'package:yuri/common/widgets/text_more/text_more.dart';
import 'package:yuri/common/widgets/translucent_row.dart';
import 'package:yuri/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo, ReplyControl, Content, Url, ReplyControl_VoteOption, Emote;
import 'package:yuri/grpc/reply.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/reply.dart';
import 'package:yuri/http/video.dart';
import 'package:yuri/pages/dynamics/widgets/vote.dart';
import 'package:yuri/pages/video/reply/widgets/desktop_reply_layout.dart';
import 'package:yuri/pages/member/widget/medal_widget.dart';
import 'package:yuri/pages/save_panel/view.dart';
import 'package:yuri/pages/video/controller.dart';
import 'package:yuri/pages/video/reply/widgets/reply_threaded_indent_box.dart';
import 'package:yuri/pages/video/reply/widgets/zan_grpc.dart';
import 'package:yuri/pages/video/reply_reply/tree.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/app_scheme.dart';
import 'package:yuri/utils/bili_utils.dart';
import 'package:yuri/utils/color_utils.dart';
import 'package:yuri/utils/danmaku_utils.dart';
import 'package:yuri/utils/date_utils.dart';
import 'package:yuri/utils/duration_utils.dart';
import 'package:yuri/utils/extension/iterable_ext.dart';
import 'package:yuri/utils/extension/num_ext.dart';
import 'package:yuri/utils/extension/selectable_region_ext.dart';
import 'package:yuri/utils/extension/string_ext.dart';
import 'package:yuri/utils/extension/theme_ext.dart';
import 'package:yuri/utils/feed_back.dart';
import 'package:yuri/utils/global_data.dart';
import 'package:yuri/utils/image_utils.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:yuri/utils/theme_utils.dart';
import 'package:yuri/utils/url_utils.dart';
import 'package:yuri/utils/utils.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:collection/collection.dart' show IterableExtension;
import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

part 'package:yuri/common/widgets/context_menu/reply_menu_helper.dart';

const _replyTextButtonStyle = ButtonStyle(
  visualDensity: VisualDensity.compact,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  padding: WidgetStatePropertyAll(EdgeInsets.zero),
);

final _colorsLight = [
  Colors.redAccent,
  Colors.orangeAccent,
  Colors.yellowAccent.shade400,
  Colors.greenAccent,
  Colors.cyanAccent,
  Colors.blueAccent,
  Colors.purpleAccent,
];

final _colorsDark = [
  Colors.red.shade900,
  Colors.orange.shade900,
  Colors.yellow.shade800,
  Colors.green.shade900,
  Colors.cyan.shade900,
  Colors.blue.shade900,
  Colors.deepPurple.shade900,
];

Widget _replyItemLayout({
  required BuildContext context,
  required Widget content,
  int depth = -1,
  bool needDivider = true,
  VoidCallback? onTap,
  VoidCallback? onLongPress,
  VoidCallback? onTapLine,
  VoidCallback? onScrollLeft,
}) {
  final colorScheme = ColorScheme.of(context);
  Widget child = Padding(
    padding: const EdgeInsets.fromLTRB(12, 14, 8, 5),
    child: content,
  );

  if (depth >= 0) {
    child = ReplyThreadedIndentBox(
      depth: depth,
      colors: colorScheme.isLight ? _colorsLight : _colorsDark,
      divColor: colorScheme.outline.withValues(alpha: 0.08),
      onTapLine: onTapLine,
      // onTapDot: (i) => debugPrint('onTapDot: $i'),
      onScrollLeft: onScrollLeft,
      child: child,
    );
  }

  if (needDivider) {
    child = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        child,
        Divider(
          indent: 55,
          endIndent: 15,
          height: 0.3,
          color: colorScheme.outline.withValues(alpha: 0.08),
        ),
      ],
    );
  }

  return Material(
    type: MaterialType.transparency,
    child: InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
      child: child,
    ),
  );
}

Widget _replyContentLayout({
  required Widget header,
  required Widget message,
  bool noPad = false,
  Widget? voteOption,
  Widget? pictures,
  Widget? actions,
  Widget? subReplies,
}) {
  final EdgeInsets padding = noPad
      ? const .symmetric(horizontal: 6)
      : const .only(left: 45, right: 6);

  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      header,
      const SizedBox(height: 10),
      if (voteOption != null) Padding(padding: padding, child: voteOption),
      Padding(padding: padding, child: message),
      if (pictures != null) ...[
        Padding(padding: padding, child: pictures),
        const SizedBox(height: 4),
      ],
      if (actions != null) ...[
        const SizedBox(height: 4),
        actions,
      ],
      if (subReplies != null)
        Padding(padding: const .only(top: 5, bottom: 12), child: subReplies),
    ],
  );
}

Widget _replyHeaderLayout({
  required BuildContext context,
  required Widget avatar,
  required Widget userInfo,
  VoidCallback? onTap,
  String? cardImage,
  String? cardNumber,
  Color? cardFanColor,
}) {
  final header = GestureDetector(
    onTap: onTap,
    child: TranslucentRow(
      spacing: 12,
      extraWidth: 46,
      children: [
        avatar,
        Flexible(child: userInfo),
      ],
    ),
  );

  if (cardImage == null) return header;

  const double cardHeight = 38;

  return Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned(
        top: 0,
        right: 0,
        height: cardHeight,
        child: CachedNetworkImage(
          height: cardHeight,
          memCacheHeight: cardHeight.cacheSize(context),
          imageUrl: ImageUtils.safeThumbnailUrl(cardImage),
          placeholder: (_, _) => const SizedBox.shrink(),
        ),
      ),
      if (cardNumber != null)
        Positioned(
          top: 0,
          right: 0,
          height: cardHeight,
          child: Center(
            child: Text(
              cardNumber,
              style: TextStyle(
                fontSize: 8,
                fontFamily: Assets.digitalNum,
                color: cardFanColor,
              ),
            ),
          ),
        ),
      Padding(padding: const .only(right: 80), child: header),
    ],
  );
}

Widget _replyUserInfoLayout({
  required Widget nameRow,
  required Widget timeLine,
}) {
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [nameRow, timeLine],
  );
}

Widget _replyUserNameRow({
  required Widget name,
  Widget? level,
  Widget? trailing,
}) {
  return Row(
    spacing: 6,
    mainAxisSize: .min,
    children: [
      Flexible(child: name),
      ?level,
      ?trailing,
    ],
  );
}

Widget _replyTextButton({
  required String label,
  required TextStyle textStyle,
  required VoidCallback? onPressed,
  Widget? icon,
}) {
  return SizedBox(
    height: 32,
    child: TextButton(
      style: _replyTextButtonStyle,
      onPressed: onPressed,
      child: icon == null
          ? Text(label, style: textStyle)
          : Row(
              spacing: 3,
              mainAxisSize: .min,
              children: [
                icon,
                Text(label, style: textStyle),
              ],
            ),
    ),
  );
}

Widget _replyTranslateButton({
  required String label,
  required Color color,
  required TextStyle textStyle,
  required VoidCallback onPressed,
}) {
  return SizedBox(
    height: 32,
    child: TextButton(
      style: _replyTextButtonStyle,
      onPressed: onPressed,
      child: Row(
        spacing: 3,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.translate, size: 16, color: color),
          Text(label, style: textStyle.copyWith(color: color)),
        ],
      ),
    ),
  );
}

Widget _replyActionBarLayout({
  required List<Widget> leftButtons,
  Widget? rightButton,
  required bool noPad,
}) {
  return Row(
    spacing: 2,
    children: [
      if (!noPad) const SizedBox(width: 36),
      ...leftButtons,
      if (rightButton != null) ...[
        const Spacer(),
        rightButton,
      ],
      const SizedBox(width: 5),
    ],
  );
}

Widget _replySubReplyListLayout({
  required BuildContext context,
  required List<Widget> items,
}) {
  final colorScheme = ColorScheme.of(context);
  return Padding(
    padding: const EdgeInsets.only(left: 42, right: 4),
    child: Material(
      animationDuration: Duration.zero,
      color: colorScheme.onInverseSurface,
      borderRadius: const BorderRadius.all(Radius.circular(6)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: items,
      ),
    ),
  );
}

(EdgeInsets, BorderRadius?) _subReplyDecoration(int index, int length) {
  if (length == 1) {
    return const (.fromLTRB(8, 5, 8, 5), .all(.circular(6)));
  }
  if (index == 0) {
    return const (.fromLTRB(8, 8, 8, 4), .vertical(top: .circular(6)));
  }
  if (index == length - 1) {
    return const (.fromLTRB(8, 4, 8, 8), .vertical(bottom: .circular(6)));
  }
  return const (.fromLTRB(8, 4, 8, 4), null);
}

Widget _morePanelLayout({
  required BuildContext context,
  required List<Widget> items,
}) {
  if (PlatformUtils.isDesktop) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: items,
      ),
    );
  }
  final colorScheme = ColorScheme.of(context);
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: Get.back,
          borderRadius: Style.bottomSheetRadius,
          child: SizedBox(
            height: 35,
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colorScheme.outline,
                  borderRadius: const .all(.circular(3)),
                ),
                child: const SizedBox(width: 32, height: 3),
              ),
            ),
          ),
        ),
        ...items,
      ],
    ),
  );
}

/// Only include loaded, visible ancestors. Reply pages can arrive unordered.
List<ReplyInfo> replyAncestorChain(
  ReplyInfo root,
  ReplyInfo target,
  Iterable<ReplyInfo> visible,
) {
  final byId = {for (final reply in visible) reply.id: reply};
  final chain = [target];
  final seen = {root.id, target.id, Int64.ZERO};
  var parent = target.parent;
  while (seen.add(parent)) {
    final reply = byId[parent];
    if (reply == null) break;
    chain.add(reply);
    parent = reply.parent;
  }
  if (root.id != target.id) chain.add(root);
  return chain.reversed.toList(growable: false);
}

// TODO: refa
class ReplyItemGrpc extends StatelessWidget {
  const ReplyItemGrpc({
    super.key,
    required this.replyItem,
    required this.replyLevel,
    this.replyReply,
    this.needDivider = true,
    this.onReply,
    this.onCommentPlusOne,
    this.onDelete,
    this.upMid,
    this.dialogueCallback,
    this.getReplyChain,
    this.getTag,
    this.onViewImage,
    this.onCheckReply,
    this.onToggleTop,
    this.historyBuilder,
    this.desktopLightbox = false,
    this.mobileThread = false,
    this.desktopThreadBuilder,
    this.onOpenDetail,

    this.depth = -1,
    this.reason,
    this.collapsed = 0,
    this.toggleCollapse,
    this.onScrollLeft,
  });
  final ReplyInfo replyItem;
  final int replyLevel;
  final void Function(ReplyInfo replyItem, int? rpid)? replyReply;
  final bool needDivider;
  final ValueChanged<ReplyInfo>? onReply;
  final Future<void> Function(ReplyInfo replyItem)? onCommentPlusOne;
  final void Function(ReplyInfo replyItem, int? subIndex)? onDelete;
  final Int64? upMid;
  final ValueChanged<ReplyInfo>? dialogueCallback;
  final ValueGetter<Iterable<ReplyInfo>>? getReplyChain;
  final ValueGetter<String>? getTag;
  final VoidCallback? onViewImage;
  final ValueChanged<ReplyInfo>? onCheckReply;
  final ValueChanged<ReplyInfo>? onToggleTop;

  /// Local history reuses the original rich body and action permissions without
  /// showing the author's own avatar or performing timeline filter lookups.
  final Widget Function(Widget content, VoidCallback showActions)?
  historyBuilder;
  final bool desktopLightbox;
  final bool mobileThread;
  final Widget Function(List<Widget> previews, bool hasMore)?
  desktopThreadBuilder;
  final VoidCallback? onOpenDetail;

  bool get _compact => desktopLightbox && depth < 0 && replyLevel > 0;

  final int depth;
  final ReasonType? reason;
  final int collapsed;
  final VoidCallback? toggleCollapse;
  final VoidCallback? onScrollLeft;

  static final _voteRegExp = RegExp(r"^\{vote:\d+?\}$");
  static final _timeRegExp = RegExp(r'^(?:\d+[:：])?\d+[:：]\d+$');
  static bool enableWordRe = Pref.enableWordRe;
  static int? replyLengthLimit = Pref.replyLengthLimit;

  Future<void> _openActions(BuildContext context, WidgetBuilder builder) {
    if (PlatformUtils.isDesktop) {
      return DesktopReplyAnchor.show(context, builder);
    }
    return showGlassSheet<void>(
      kind: SheetKind.actions,
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxWidth: min(640, MediaQuery.shortestSideOf(context)),
      ),
      builder: builder,
    );
  }

  Future<void> _showMore(BuildContext context) => _openActions(
    context,
    (sheet) => _morePanel(
      context: sheet,
      item: replyItem,
      onDelete: onDelete == null ? null : () => onDelete!(replyItem, null),
      isSubReply: false,
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (historyBuilder case final builder?) {
      final colors = ColorScheme.of(context);
      final control = replyItem.replyControl;
      return builder(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (control.hasVoteOption())
              _buildVoteOption(context, colors, control.voteOption),
            _buildMessageWidget(context, colors, control),
            if (_buildPictures() case final pictures?)
              Padding(padding: const EdgeInsets.only(top: 8), child: pictures),
          ],
        ),
        () => _showMore(context),
      );
    }
    return FollowedUploaderCommentFilter(
      reply: replyItem,
      registerReply: reason == null,
      builder: _buildFiltered,
    );
  }

  Widget _buildFiltered(BuildContext context) {
    final hideExisting = ReplyGrpc.needRemoveAuthorGrpc(replyItem);
    if (hideExisting && reason == null) return const SizedBox.shrink();
    final hideFollowed = FollowedUploaderCommentSettings.replyFilter.isHidden(
      replyItem,
      includeAuthor: reason == null,
    );
    if (hideFollowed) return const SizedBox.shrink();

    final colorScheme = ColorScheme.of(context);

    return reason != null
        ? _buildPlaceholder(
            context,
            colorScheme,
            hideAuthor: hideExisting || hideFollowed,
          )
        : PlatformUtils.isDesktop && replyLevel > 0
        ? DesktopReplyAnchor(
            child: Builder(
              builder: (anchor) => _buildCommon(anchor, colorScheme),
            ),
          )
        : _buildCommon(context, colorScheme);
  }

  Widget _buildPlaceholder(
    BuildContext context,
    ColorScheme colorScheme, {
    required bool hideAuthor,
  }) {
    return _replyItemLayout(
      context: context,
      depth: depth,
      needDivider: needDivider,
      onTap: () {}, // 使InkWell能点着玩
      onTapLine: toggleCollapse,
      onScrollLeft: onScrollLeft,
      content: _replyContentLayout(
        noPad: true,
        header: hideAuthor
            ? const SizedBox.shrink()
            : _buildHeader(context, colorScheme),
        message: TextMore(
          reason!.localizedDescription(context.l10n),
          primary: colorScheme.primary,
          style: TextStyle(
            height: 1.75,
            fontSize: 14,
            color: colorScheme.error,
          ),
        ),
        actions: _replyActionBarLayout(
          noPad: true,
          leftButtons: [
            _replyTextButton(
              label: collapsed == 0
                  ? context.l10n.replyCollapse
                  : context.l10n.replyExpandCount(collapsed),
              textStyle: _getActionStyle(colorScheme),
              onPressed: toggleCollapse,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommon(BuildContext context, ColorScheme colorScheme) {
    final replyControl = replyItem.replyControl;
    final noPad = replyLevel == 0 || depth >= 0;
    if (mobileThread) return _mobileComment(context, colorScheme, replyControl);
    if (_compact) return _desktopComment(context, colorScheme, replyControl);
    return _replyItemLayout(
      context: context,
      depth: depth,
      needDivider: needDivider,
      onTap: replyReply == null ? null : () => replyReply!(replyItem, null),
      onLongPress: replyLevel == 0 ? null : () => _showMore(context),
      onTapLine: toggleCollapse,
      onScrollLeft: onScrollLeft,
      content: _replyContentLayout(
        noPad: noPad,
        header: _buildHeader(context, colorScheme),
        voteOption: replyControl.hasVoteOption()
            ? _buildVoteOption(context, colorScheme, replyControl.voteOption)
            : null,
        message: _buildMessageWidget(context, colorScheme, replyControl),
        pictures: _buildPictures(),
        actions: replyLevel == 0
            ? null
            : buttonAction(context, colorScheme, replyControl, noPad),
        subReplies: replyLevel == 1 && replyItem.count > Int64.ZERO
            ? _replyItemRow(context, colorScheme, replyItem.replies)
            : null,
      ),
    );
  }

  Widget _mobileComment(
    BuildContext context,
    ColorScheme colors,
    ReplyControl control,
  ) {
    final nested = replyLevel != 1;
    final header = _buildHeader(context, colors);
    final actions = buttonAction(context, colors, control);
    final body = _buildMessageWidget(context, colors, control);
    final pictures = _buildPictures();
    final replies =
        !nested &&
            (replyItem.count > Int64.ZERO || replyItem.replies.isNotEmpty)
        ? _replyItemRow(context, colors, replyItem.replies)
        : null;
    final respond = onReply == null ? null : () => onReply!(replyItem);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: replyReply == null
            ? respond
            : () => replyReply!(replyItem, null),
        onLongPress: () => _showMore(context),
        child: Padding(
          padding: nested
              ? const EdgeInsets.symmetric(vertical: 7)
              : const EdgeInsets.fromLTRB(12, 14, 12, 0),
          child: ZanButtonGrpc(
            replyItem: replyItem,
            desktopHeader: (like, dislike) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: header),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 78),
                      child: like,
                    ),
                  ],
                ),
                Padding(
                  padding: EdgeInsets.only(
                    left: nested ? 0 : 46,
                    top: 6,
                    bottom: nested ? 0 : 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (control.hasVoteOption())
                        _buildVoteOption(context, colors, control.voteOption),
                      body,
                      if (pictures != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: pictures,
                        ),
                      Row(
                        children: [
                          Expanded(child: actions),
                          dislike,
                          IconButton(
                            tooltip: MaterialLocalizations.of(context)
                                .moreButtonTooltip,
                            icon: const Icon(Icons.more_horiz, size: 19),
                            color: colors.outline,
                            onPressed: () => _showMore(context),
                          ),
                        ],
                      ),
                      ?replies,
                    ],
                  ),
                ),
                if (needDivider)
                  Divider(
                    height: 1,
                    thickness: .5,
                    color: colors.outline.withValues(alpha: .15),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _desktopComment(
    BuildContext context,
    ColorScheme colors,
    ReplyControl control,
  ) {
    final mid = ReplyGrpc.authorMid(replyItem);
    final openThread = replyReply;
    return DesktopReplyLayout(
      reply: replyItem,
      nested: replyLevel != 1,
      isOwner: mid == upMid?.toInt(),
      divider: needDivider,
      onToggle: openThread == null ? null : () => openThread(replyItem, null),
      onMore: () => _showMore(context),
      onAuthor: () => Get.toNamed('/member?mid=$mid'),
      onRespond: onReply == null
          ? null
          : () {
              feedBack();
              onReply!(replyItem);
            },
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (control.hasVoteOption())
            _buildVoteOption(context, colors, control.voteOption),
          _buildMessageWidget(context, colors, control),
          if (_buildPictures() case final pictures?)
            Padding(padding: const EdgeInsets.only(top: 7), child: pictures),
        ],
      ),
      thread:
          desktopThreadBuilder != null &&
              (replyItem.count > Int64.ZERO || replyItem.replies.isNotEmpty)
          ? _replyItemRow(context, colors, replyItem.replies)
          : null,
    );
  }

  Widget _buildHeader(BuildContext context, ColorScheme colorScheme) {
    final member = replyItem.member;
    final hasCard =
        !mobileThread &&
        PendantAvatar.showDecorate &&
        replyItem.hasMemberV2() &&
        replyItem.memberV2.garb.hasCardImage();
    final hasCardNumber = hasCard && replyItem.memberV2.garb.hasCardNumber();

    return _replyHeaderLayout(
      context: context,
      onTap: replyItem.mid.isZero
          ? null
          : () {
              feedBack();
              Get.toNamed('/member?mid=${replyItem.mid}');
            },
      avatar: PendantAvatar(
        member.face,
        size: mobileThread && replyLevel == 2 ? 26 : 34,
        badgeSize: 14,
        vipStatus: member.vipStatus.toInt(),
        officialType: member.hasOfficialVerifyType()
            ? member.officialVerifyType.toInt()
            : null,
        pendantImage: member.hasGarbPendantImage()
            ? member.garbPendantImage
            : null,
      ),
      userInfo: _buildUserInfo(colorScheme),
      cardImage: hasCard ? replyItem.memberV2.garb.cardImage : null,
      cardNumber: hasCardNumber
          ? '${replyItem.memberV2.garb.fanNumPrefix}\n${replyItem.memberV2.garb.cardNumber}'
          : null,
      cardFanColor: hasCardNumber
          ? ColourUtils.parseColor(replyItem.memberV2.garb.cardFanColor)
          : null,
    );
  }

  Widget _buildUserInfo(ColorScheme colorScheme) {
    final member = replyItem.member;
    final isVip = member.vipStatus > 0 && member.vipType == 2;

    Widget? trailing;
    if (replyItem.hasMid() && upMid == replyItem.mid) {
      trailing = const PBadge(
        text: 'UP',
        size: .small,
        isStack: false,
        fontSize: 9,
      );
    } else if (GlobalData().showMedal && member.hasFansMedalLevel()) {
      trailing = MedalWidget(
        medalName: member.fansMedalName,
        level: member.fansMedalLevel.toInt(),
        backgroundColor: DmUtils.decimalToColor(member.fansMedalColor.toInt()),
        nameColor: DmUtils.decimalToColor(member.fansMedalColorName.toInt()),
        padding: const .symmetric(horizontal: 6, vertical: 1.5),
      );
    }

    return _replyUserInfoLayout(
      nameRow: _replyUserNameRow(
        name: Text(
          member.name,
          maxLines: 1,
          overflow: .ellipsis,
          style: TextStyle(
            color: isVip
                ? colorScheme.vipColor
                : mobileThread
                ? colorScheme.onSurface
                : colorScheme.outline,
            fontWeight: mobileThread ? FontWeight.w600 : null,
            fontSize: 13,
          ),
        ),
        level: BiliUtils.levelPicture(
          member.level.toInt(),
          isSeniorMember: member.isSeniorMember == 1,
          height: 11,
        ),
        trailing: trailing,
      ),
      timeLine: Text.rich(
        maxLines: 1,
        overflow: .ellipsis,
        style: TextStyle(fontSize: 11, color: colorScheme.outline),
        TextSpan(
          text: replyLevel == 0
              ? DateFormatUtils.format(
                  replyItem.ctime.toInt(),
                  format: DateFormatUtils.longFormatDs,
                )
              : DateFormatUtils.dateFormat(replyItem.ctime.toInt()),
          children: [
            if (replyItem.replyControl.hasLocation())
              TextSpan(text: ' ${replyItem.replyControl.location}'),
            if (LuaContent.badge(replyItem) case final badge?)
              TextSpan(
                text: '  $badge',
                style: TextStyle(color: colorScheme.primary),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildVoteOption(
    BuildContext context,
    ColorScheme colorScheme,
    ReplyControl_VoteOption voteOption,
  ) {
    return Text.rich(
      TextSpan(
        children: [
          switch (voteOption.labelKind) {
            .RED => TextSpan(
              text: '${context.l10n.replyVoteRedSide}  ',
              style: TextStyle(color: colorScheme.vipColor),
            ),
            .BLUE => TextSpan(
              text: '${context.l10n.replyVoteBlueSide}  ',
              style: TextStyle(color: colorScheme.blue),
            ),
            _ => TextSpan(
              text: '${context.l10n.commonVote}  ',
              style: TextStyle(color: colorScheme.outline),
            ),
          },
          TextSpan(text: voteOption.desc),
        ],
      ),
      style: TextStyle(
        height: 1.75,
        fontSize: 12,
        color: colorScheme.onSurfaceVariant,
      ),
    );
  }

  Widget _buildMessageWidget(
    BuildContext context,
    ColorScheme colorScheme,
    ReplyControl replyControl,
  ) {
    final message = _ReplyMessage(
      key: ValueKey((replyItem.oid, replyItem.id)),
      primary: colorScheme.primary,
      style: mobileThread
          ? TextStyle(height: 1.58, fontSize: replyLevel == 1 ? 15 : 14)
          : _compact
          ? TextStyle(height: 1.56, fontSize: replyLevel == 1 ? 15 : 13.5)
          : const TextStyle(height: 1.75, fontSize: 14),
      maxLines: replyLevel == 1 ? replyLengthLimit : null,
      text: TextSpan(
        children: [
          if (replyControl.isUpTop ||
              (_compact &&
                  (replyControl.isAdminTop || replyControl.isVoteTop))) ...[
            const WidgetSpan(
              alignment: .middle,
              child: PBadge(
                text: 'TOP',
                size: .small,
                isStack: false,
                type: .line_primary,
                fontSize: 9,
                textScaleFactor: 1,
              ),
            ),
            const TextSpan(text: ' '),
          ],
          _buildMessage(
            context,
            colorScheme,
            replyControl.showTranslation
                ? replyItem.translatedContent
                : replyItem.content,
            replyControl,
          ),
        ],
      ),
    );
    if (replyLevel == 0 || !PlatformUtils.isDesktop) return message;
    return DesktopReplySelection.body(
      context,
      Builder(
        builder: (bodyContext) {
          void more() {
            if (_compact) {
              DesktopReplyLayout.showMoreFromBody(bodyContext);
            } else {
              _showMore(context);
            }
          }

          return GestureDetector(
            excludeFromSemantics: true,
            // SelectionArea consumes primary clicks. Keep the original thread
            // action on this side of its gesture arena; text links win first.
            onTap: replyReply == null
                ? null
                : () => replyReply!(replyItem, null),
            onLongPress: more,
            onSecondaryTap: more,
            child: message,
          );
        },
      ),
    );
  }

  Widget? _buildPictures() {
    final pictures = replyItem.content.pictures;
    if (pictures.isEmpty) return null;
    return ImageGridView(
      picArr: pictures
          .map(
            (item) => ImageModel(
              width: item.imgWidth,
              height: item.imgHeight,
              url: item.imgSrc,
            ),
          )
          .toList(),
      onViewImage: onViewImage,
      fullScreen: desktopLightbox,
      scrollWheelZoom: desktopLightbox,
    );
  }

  Widget _buildTranslateBtn(
    BuildContext context,
    ColorScheme colorScheme,
    ReplyControl replyControl,
    TextStyle textStyle,
  ) {
    late bool isProcessing = false;
    final color = replyControl.showTranslation
        ? colorScheme.primary
        : colorScheme.outline.withValues(alpha: 0.8);
    return _replyTranslateButton(
      label: replyControl.showTranslation
          ? context.l10n.commonOriginal
          : context.l10n.commonTranslate,
      color: color,
      textStyle: textStyle,
      onPressed: () async {
        if (replyControl.showTranslation) {
          replyControl.showTranslation = false;
          (context as Element).markNeedsBuild();
        } else {
          if (isProcessing) return;
          if (replyItem.hasTranslatedContent()) {
            replyControl.showTranslation = true;
            (context as Element).markNeedsBuild();
            return;
          }
          isProcessing = true;
          final l10n = context.l10n;
          final res = await ReplyGrpc.translateReply(
            type: replyItem.type,
            oid: replyItem.oid,
            rpid: replyItem.id,
          );
          if (res case Success(:final response)) {
            final item = response.translatedReplies[replyItem.id];
            if (item != null && item.hasTranslatedContent()) {
              replyControl.showTranslation = true;
              replyItem.translatedContent = item.translatedContent;
              if (context.mounted) {
                (context as Element).markNeedsBuild();
              }
            } else {
              SmartDialog.showToast(l10n.replyTranslationEmpty);
            }
          } else if (res case Error(:final errMsg)) {
            SmartDialog.showToast(
              l10n.replyTranslationFailed(errMsg ?? ''),
            );
          }
          isProcessing = false;
        }
      },
    );
  }

  TextStyle _getActionStyle(ColorScheme colorScheme) => TextStyle(
    height: 1,
    fontSize: 12,
    fontWeight: .normal,
    color: colorScheme.outline,
  );

  Widget buttonAction(
    BuildContext context,
    ColorScheme colorScheme,
    ReplyControl replyControl, [
    bool noPad = false,
  ]) {
    final textStyle = _getActionStyle(colorScheme);

    Widget? dialogBtn;
    if (replyLevel == 2 &&
        needDivider &&
        replyItem.id != replyItem.dialog &&
        dialogueCallback != null) {
      dialogBtn = _replyTextButton(
        label: context.l10n.replyViewConversation,
        textStyle: textStyle,
        onPressed: () {
          dialogueCallback?.call(replyItem);
        },
      );
    } else if (replyLevel == 3 && replyItem.parent != replyItem.root) {
      dialogBtn = _replyTextButton(
        label: context.l10n.replyJumpToReply,
        textStyle: textStyle,
        onPressed: () {
          dialogueCallback?.call(replyItem);
        },
      );
    } else if (toggleCollapse != null) {
      dialogBtn = _replyTextButton(
        label: collapsed == 0
            ? context.l10n.replyCollapse
            : context.l10n.replyExpandCount(collapsed),
        textStyle: textStyle,
        onPressed: toggleCollapse,
      );
    }

    final leftButtons = <Widget>[
      if (onReply != null)
        _replyTextButton(
          label: context.l10n.commonReply,
          textStyle: textStyle,
          icon: Icon(
            Icons.reply,
            size: 18,
            color: colorScheme.outline.withValues(alpha: 0.8),
          ),
          onPressed: () {
            feedBack();
            onReply!(replyItem);
          },
        ),
      if (onCommentPlusOne != null)
        Obx(() {
          final settingsRevision = Pref.commentPlusOneSettingsRevision.value;
          final mode = Pref.commentPlusOneMode;
          final enabled = mode.isEnabledForOwner(
            ownerMid: upMid?.toInt(),
            selectedOwnerMids: Pref.commentPlusOneUpMids,
          );
          if (!enabled) return const SizedBox.shrink();
          return CommentPlusOneButton(
            key: ValueKey(settingsRevision),
            replyItem: replyItem,
            onPressed: onCommentPlusOne!,
            isSupported: CommentPlusOneRequest.fromReply(replyItem) != null,
          );
        }),
      if (replyControl.translationSwitch ==
          .TRANSLATION_SWITCH_SHOW_TRANSLATION)
        _buildTranslateBtn(
          context,
          colorScheme,
          replyControl,
          textStyle,
        ),
      if (!_compact &&
          replyControl.cardLabels.isNotEmpty &&
          replyControl.translationSwitch !=
              .TRANSLATION_SWITCH_SHOW_TRANSLATION)
        Text(
          dialogBtn != null
              ? replyControl.cardLabels.first.textContent
              : replyControl.cardLabels.map((e) => e.textContent).join('  '),
          style: textStyle.copyWith(color: colorScheme.secondary),
        ),
      ?dialogBtn,
    ];
    if (_compact || mobileThread) {
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: leftButtons,
      );
    }
    return _replyActionBarLayout(
      noPad: noPad,
      leftButtons: leftButtons,
      rightButton: ZanButtonGrpc(replyItem: replyItem),
    );
  }

  Widget _replyItemRow(
    BuildContext context,
    ColorScheme colorScheme,
    List<ReplyInfo> replies,
  ) {
    final visible = replies.indexed
        .where(
          (entry) =>
              !ReplyGrpc.needRemoveAuthorGrpc(entry.$2) &&
              !FollowedUploaderCommentSettings.replyFilter.isHidden(entry.$2),
        )
        .toList(growable: false);
    if (desktopThreadBuilder case final buildThread?) {
      const previewLimit = 2;
      final previews = <Widget>[
        for (final (index, child) in visible.take(previewLimit))
          _buildSubReplyItem(
            context: context,
            colorScheme: colorScheme,
            childReply: child,
            index: index,
            originalIndex: index,
            length: visible.length,
          ),
      ];
      return buildThread(
        previews,
        visible.length > previewLimit ||
            replies.length < replyItem.count.toInt(),
      );
    }
    final extraRow = visible.length < replyItem.count.toInt();
    final length = visible.length + (extraRow ? 1 : 0);

    return _replySubReplyListLayout(
      context: context,
      items: [
        for (var i = 0; i < visible.length; i++)
          _buildSubReplyItem(
            context: context,
            colorScheme: colorScheme,
            childReply: visible[i].$2,
            index: i,
            originalIndex: visible[i].$1,
            length: length,
          ),
        if (extraRow)
          _buildMoreRepliesRow(
            context: context,
            colorScheme: colorScheme,
            length: length,
          ),
      ],
    );
  }

  Widget _buildSubReplyItem({
    required BuildContext context,
    required ColorScheme colorScheme,
    required ReplyInfo childReply,
    required int index,
    required int originalIndex,
    required int length,
  }) {
    final (padding, borderRadius) = _subReplyDecoration(index, length);

    final desktop = desktopThreadBuilder != null;
    final mid = desktop
        ? Int64(ReplyGrpc.authorMid(childReply))
        : childReply.member.mid;
    final isOwner = desktop ? mid > 0 && mid == upMid : childReply.mid == upMid;
    final name = desktop && childReply.member.name.isEmpty
        ? childReply.memberV2.basic.name
        : childReply.member.name;
    final metadata = desktop
        ? [
            DateFormatUtils.dateFormat(
              childReply.ctime.toInt(),
              localizations: context.l10n,
            ),
            childReply.replyControl.location,
          ].where((label) => label.isNotEmpty).join(' ')
        : '';

    void showMore() => _openActions(
      context,
      (context) => _morePanel(
        context: context,
        item: childReply,
        previewChain: () => replyAncestorChain(
          replyItem,
          childReply,
          replyItem.replies.where(
            (entry) =>
                !ReplyGrpc.needRemoveAuthorGrpc(entry) &&
                !FollowedUploaderCommentSettings.replyFilter.isHidden(entry),
          ),
        ),
        onDelete: onDelete == null
            ? null
            : () {
                if (desktopThreadBuilder != null) {
                  onDelete!(childReply, null);
                } else {
                  onDelete!(replyItem, originalIndex);
                }
              },
        isSubReply: true,
      ),
    );

    return InkWell(
      borderRadius: borderRadius,
      onTap: mobileThread && onReply != null
          ? () => onReply!(childReply)
          : () => replyReply?.call(replyItem, childReply.id.toInt()),
      onLongPress: showMore,
      onSecondaryTap: PlatformUtils.isMobile ? null : showMore,
      child: Padding(
        padding: mobileThread
            ? const EdgeInsets.symmetric(vertical: 4)
            : _compact
            ? const EdgeInsets.symmetric(vertical: 2)
            : padding,
        child: TextEllipsis.rich(
          style: TextStyle(
            height: _compact ? 1.4 : 1.6,
            fontSize: _compact ? 13 : 14,
            color: colorScheme.onSurface.withValues(alpha: 0.85),
          ),
          overflow: TextOverflow.ellipsis,
          maxLines: 2,
          TextSpan(
            children: [
              TextSpan(
                text: name,
                style: TextStyle(color: colorScheme.primary),
                recognizer: NoDeadlineTapGestureRecognizer()
                  ..onTap = () {
                    feedBack();
                    if (!desktop || mid > 0) Get.toNamed('/member?mid=$mid');
                  },
              ),
              if (isOwner) ...[
                const TextSpan(text: ' '),
                const WidgetSpan(
                  alignment: .middle,
                  child: PBadge(
                    text: 'UP',
                    size: .small,
                    isStack: false,
                    fontSize: 9,
                    textScaleFactor: 1,
                  ),
                ),
                const TextSpan(text: ' '),
              ],
              if (LuaContent.badge(childReply) case final badge?)
                TextSpan(
                  text: '  $badge',
                  style: TextStyle(color: colorScheme.primary, fontSize: 11),
                ),
              if (childReply.root == childReply.parent)
                const TextSpan(text: ': ')
              else if (!isOwner)
                const TextSpan(text: ' '),
              _buildMessage(
                context,
                colorScheme,
                childReply.content,
                childReply.replyControl,
              ),
              if (metadata.isNotEmpty)
                TextSpan(
                  text: '  $metadata',
                  style: TextStyle(
                    color: colorScheme.onSurfaceVariant.withValues(alpha: .79),
                    fontSize: 11.5,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMoreRepliesRow({
    required BuildContext context,
    required ColorScheme colorScheme,
    required int length,
  }) {
    final isSingle = length == 1;
    return InkWell(
      onTap: () => replyReply?.call(replyItem, null),
      borderRadius: isSingle
          ? const .all(.circular(6))
          : const .vertical(bottom: .circular(6)),
      child: Padding(
        padding: isSingle
            ? const .fromLTRB(8, 6, 8, 6)
            : const .fromLTRB(8, 5, 8, 8),
        child: Text.rich(
          TextSpan(
            style: const TextStyle(fontSize: 12),
            children: [
              if (replyItem.replyControl.upReply)
                TextSpan(
                  text: '${context.l10n.replyUploaderAndOthers} ',
                  style: TextStyle(
                    color: colorScheme.onSurface.withValues(alpha: 0.85),
                  ),
                ),
              TextSpan(
                text: context.l10n.replyCount(replyItem.count.toInt()),
                style: TextStyle(color: colorScheme.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InlineSpan _buildMessage(
    BuildContext context,
    ColorScheme colorScheme,
    Content content,
    ReplyControl replyControl,
  ) {
    final List<InlineSpan> spanChildren = <InlineSpan>[];
    bool hasNote = false;

    final urlKeys = content.urls.keys;
    // 构建正则表达式
    final List<String> specialTokens = [
      ...content.emotes.keys,
      ...content.topics.keys.map((e) => '#$e#'),
      ...content.atNameToMid.keys.map((e) => '@$e'),
      ...urlKeys,
    ];
    String patternStr = [
      ...specialTokens.map(RegExp.escape),
      r'(?:\d+[:：])?\d+[:：]\d+',
      r'\{vote:\d+?\}',
      Constants.urlRegex.pattern,
    ].join('|');
    final RegExp pattern = RegExp(patternStr);

    late List<String> matchedUrls = [];

    void addPlainTextSpan(str) {
      spanChildren.add(TextSpan(text: str));
    }

    void addUrl(String matchStr, Url url, {bool addPlainText = false}) {
      if (url.extra.isWordSearch && !enableWordRe) {
        if (addPlainText) {
          addPlainTextSpan(matchStr);
        }
        return;
      }
      final isCv = url.clickReport.startsWith('{"cvid');
      if (isCv) {
        hasNote = true;
      }
      final children = [
        if (!isCv && url.hasPrefixIcon())
          WidgetSpan(
            child: CachedNetworkImage(
              height: 19,
              memCacheHeight: 19.cacheSize(context),
              color: colorScheme.primary,
              imageUrl: ImageUtils.thumbnailUrl(url.prefixIcon),
              placeholder: (_, _) => const SizedBox.shrink(),
            ),
          ),
        TextSpan(
          text: isCv ? '[${context.l10n.commonNote}] ' : url.title,
          style: TextStyle(color: colorScheme.primary),
          recognizer: NoDeadlineTapGestureRecognizer()
            ..onTap = () {
              if (url.appUrlSchema.isEmpty) {
                if (RegExp(
                  r'^(av|bv)',
                  caseSensitive: false,
                ).hasMatch(matchStr)) {
                  UrlUtils.matchUrlPush(matchStr, '');
                } else {
                  RegExpMatch? match = RegExp(
                    r'^cv(\d+)$|/read/cv(\d+)|note-app/view\?cvid=(\d+)',
                    caseSensitive: false,
                  ).firstMatch(matchStr);
                  String? cvid =
                      match?.group(1) ?? match?.group(2) ?? match?.group(3);
                  if (cvid != null) {
                    Get.toNamed(
                      '/articlePage',
                      parameters: {
                        'id': cvid,
                        'type': 'read',
                      },
                    );
                    return;
                  }
                  PageUtils.handleWebview(matchStr);
                }
              } else {
                if (url.extra.isWordSearch) {
                  Get.toNamed(
                    '/searchResult',
                    parameters: {'keyword': url.title},
                  );
                } else {
                  PageUtils.handleWebview(matchStr);
                }
              }
            },
        ),
      ];
      if (isCv) {
        spanChildren.insertAll(0, children);
      } else {
        spanChildren.addAll(children);
      }
    }

    // 分割文本并处理每个部分
    content.message.splitMapJoin(
      pattern,
      onMatch: (Match match) {
        String matchStr = match[0]!;
        late final name = matchStr.substring(1);
        late final topic = matchStr.substring1;
        if (content.emotes.containsKey(matchStr)) {
          // 处理表情
          final emote = content.emotes[matchStr]!;
          final size = emote.size.toInt() * 20.0;
          final url = emote.hasWebpUrl()
              ? emote.webpUrl
              : emote.hasGifUrl()
              ? emote.gifUrl
              : emote.url;
          spanChildren.add(
            WidgetSpan(
              child: emoteTooltipBuilder(
                url: url,
                emote: matchStr,
                triggerMode: .tap,
                jumpUrl: emote.hasJumpUrl() ? emote.jumpUrl : null,
                colorScheme: colorScheme,
                child: NetworkImgLayer(
                  src: url,
                  type: .emote,
                  width: size,
                  height: size,
                ),
              ),
            ),
          );
        } else if (matchStr.startsWith("@") &&
            content.atNameToMid.containsKey(name)) {
          // 处理@用户
          spanChildren.add(
            TextSpan(
              text: matchStr,
              style: TextStyle(color: colorScheme.primary),
              recognizer: NoDeadlineTapGestureRecognizer()
                ..onTap = () =>
                    Get.toNamed('/member?mid=${content.atNameToMid[name]}'),
            ),
          );
        } else if (_voteRegExp.hasMatch(matchStr)) {
          spanChildren.add(
            TextSpan(
              text: context.l10n.replyVoteTitle(content.vote.title),
              style: TextStyle(color: colorScheme.primary),
              recognizer: NoDeadlineTapGestureRecognizer()
                ..onTap = () =>
                    showVoteDialog(context, content.vote.id.toInt()),
            ),
          );
        } else if (_timeRegExp.hasMatch(matchStr)) {
          matchStr = matchStr.replaceAll('：', ':');
          bool isValid = false;
          try {
            final ctr = Get.find<VideoDetailController>(
              tag: getTag?.call() ?? Get.arguments['heroTag'],
            );
            isValid =
                DurationUtils.parseDuration(matchStr) * 1000 <=
                ctr.data.timeLength!;
          } catch (e) {
            if (kDebugMode) debugPrint('failed to validate: $e');
          }
          spanChildren.add(
            TextSpan(
              text: isValid ? ' $matchStr ' : matchStr,
              style: isValid ? TextStyle(color: colorScheme.primary) : null,
              recognizer: isValid
                  ? (NoDeadlineTapGestureRecognizer()
                      ..onTap = () {
                        // 跳转到指定位置
                        try {
                          SmartDialog.showToast(
                            context.l10n.replyJumpTo(matchStr),
                          );
                          Get.find<VideoDetailController>(
                            tag: getTag?.call() ?? Get.arguments['heroTag'],
                          ).plPlayerController.seekToFromUser(
                            Duration(
                              seconds: DurationUtils.parseDuration(matchStr),
                            ),
                            isSeek: false,
                          );
                        } catch (e) {
                          SmartDialog.showToast(
                            context.l10n.replyJumpFailed(e.toString()),
                          );
                        }
                      })
                  : null,
            ),
          );
        } else {
          final url = content.urls[matchStr];
          if (url != null && !matchedUrls.contains(matchStr)) {
            addUrl(matchStr, url, addPlainText: true);
            // 只显示一次
            matchedUrls.add(matchStr);
          } else if (matchStr.length > 1 && content.topics[topic] != null) {
            spanChildren.add(
              TextSpan(
                text: matchStr,
                style: TextStyle(color: colorScheme.primary),
                recognizer: NoDeadlineTapGestureRecognizer()
                  ..onTap = () {
                    Get.toNamed(
                      '/searchResult',
                      parameters: {'keyword': topic},
                    );
                  },
              ),
            );
          } else if (Constants.urlRegex.hasMatch(matchStr)) {
            spanChildren.add(
              TextSpan(
                text: matchStr,
                style: TextStyle(color: colorScheme.primary),
                recognizer: NoDeadlineTapGestureRecognizer()
                  ..onTap = () => PageUtils.handleWebview(matchStr),
              ),
            );
          } else {
            addPlainTextSpan(matchStr);
          }
        }
        return '';
      },
      onNonMatch: (String nonMatchStr) {
        addPlainTextSpan(nonMatchStr);
        return nonMatchStr;
      },
    );

    // if (urlKeys.isNotEmpty) {
    //   List<String> unmatchedItems = urlKeys
    //       .where((url) => !matchedUrls.contains(url))
    //       .toList();
    //   if (unmatchedItems.isNotEmpty) {
    //     for (final patternStr in unmatchedItems) {
    //       addUrl(patternStr, content.urls[patternStr]!);
    //     }
    //   }
    // }

    if (!hasNote && replyControl.isNote && replyControl.isNoteV2) {
      final Color color;
      NoDeadlineTapGestureRecognizer? recognizer;

      final hasClickUrl = content.richText.note.hasClickUrl();
      if (hasClickUrl || content.richText.opus.hasOpusId()) {
        color = colorScheme.primary;
        recognizer = NoDeadlineTapGestureRecognizer()
          ..onTap = () => hasClickUrl
              ? PiliScheme.routePushFromUrl(content.richText.note.clickUrl)
              : Get.toNamed(
                  '/articlePage',
                  parameters: {
                    'id': content.richText.opus.opusId.toString(),
                    'type': 'opus',
                  },
                );
      } else {
        color = colorScheme.secondary;
      }
      spanChildren.insert(
        0,
        TextSpan(
          text: '[${context.l10n.commonNote}] ',
          style: TextStyle(color: color),
          recognizer: recognizer,
        ),
      );
    }

    return TextSpan(children: spanChildren);
  }

  Widget _savedReply(ReplyInfo reply, [bool divider = true]) => ReplyItemGrpc(
    replyItem: reply,
    replyLevel: 0,
    upMid: upMid,
    needDivider: divider,
  );

  void _saveChain(List<ReplyInfo> chain) {
    if (chain.isEmpty) return;
    SavePanel.show(
      item: chain,
      content: Builder(
        builder: (context) => Column(
          children: [
            if (chain.first.parent == .ZERO) ...[
              _savedReply(chain.first, false),
              Divider(
                height: 20,
                color: Theme.of(context).dividerColor.withValues(alpha: 0.1),
                thickness: 3.5,
              ),
              ...chain.skip(1).map(_savedReply),
            ] else
              ...chain.map(_savedReply),
          ],
        ),
      ),
    );
  }

  Widget _morePanel({
    required BuildContext context,
    required ReplyInfo item,
    required VoidCallback? onDelete,
    required bool isSubReply,
    ValueGetter<Iterable<ReplyInfo>>? previewChain,
  }) {
    final desktop = PlatformUtils.isDesktop;
    final chain = desktop
        ? null
        : (previewChain ?? getReplyChain)?.call().toList(
            growable: false,
          );
    late final message = item.content.message;
    final ownerMid = Int64(Accounts.main.mid);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final errorColor = colorScheme.error;
    final style = theme.textTheme.titleSmall!;

    final canScore =
        OjinjinNanoModel.instance.isAvailable &&
        AiCommentFilterSettings.enabled &&
        message.trim().isNotEmpty;
    final panel = _morePanelLayout(
      context: context,
      items: [
        if (!PlatformUtils.isDesktop && message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: min(120, MediaQuery.sizeOf(context).height * .2),
              ),
              child: SingleChildScrollView(
                child: SelectionText(
                  message,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ),
          ),
        if (!desktop && !isSubReply && onOpenDetail != null)
          ListTile(
            onTap: () {
              Navigator.of(context).pop();
              onOpenDetail!();
            },
            minLeadingWidth: 0,
            leading: const Icon(Icons.forum_outlined, size: 19),
            title: Text(context.l10n.replyDetails, style: style),
          ),
        if (desktop || canScore)
          ListTile(
            enabled: canScore,
            onTap: () {
              final navigator = Navigator.of(context, rootNavigator: true);
              Navigator.of(context).pop();
              showGlassDialog<void>(
                context: navigator.context,
                builder: (_) => OjinjinScoreDialog(text: message),
              );
            },
            minLeadingWidth: 0,
            leading: const Icon(Icons.analytics_outlined, size: 19),
            title: Text(
              context.l10n.replyNanoScoreAction,
              style: canScore
                  ? style
                  : style.copyWith(color: theme.disabledColor),
            ),
          ),
        if (!desktop && (ownerMid == upMid || ownerMid == item.member.mid))
          ListTile(
            onTap: () async {
              final l10n = context.l10n;
              Navigator.of(context).pop();
              bool? isDelete = await showGlassDialog<bool>(
                context: context,
                builder: (context) {
                  final colorScheme = ColorScheme.of(context);
                  return AlertDialog(
                    title: Text(l10n.replyDeleteComment),
                    content: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${l10n.replyConfirmDeleteComment}\n\n',
                          ),
                          if (ownerMid != item.member.mid) ...[
                            TextSpan(
                              text: '@${item.member.name}',
                              style: TextStyle(color: colorScheme.primary),
                            ),
                            const TextSpan(text: ':\n'),
                          ],
                          TextSpan(text: message),
                        ],
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Get.back(result: false),
                        child: Text(
                          l10n.commonCancel,
                          style: TextStyle(color: colorScheme.outline),
                        ),
                      ),
                      TextButton(
                        onPressed: () => Get.back(result: true),
                        child: Text(l10n.commonConfirm),
                      ),
                    ],
                  );
                },
              );
              if (isDelete == null || !isDelete) {
                return;
              }
              SmartDialog.showLoading(msg: l10n.commonDeleting);
              final res = await VideoHttp.replyDel(
                type: item.type.toInt(),
                oid: item.oid.toInt(),
                rpid: item.id.toInt(),
              );
              SmartDialog.dismiss();
              if (res.isSuccess) {
                SmartDialog.showToast(l10n.commonDeleteSucceeded);
                onDelete?.call();
              } else {
                SmartDialog.showToast(
                  l10n.commonDeleteFailed(res.toString()),
                );
              }
            },
            minLeadingWidth: 0,
            leading: Icon(Icons.delete_outlined, color: errorColor, size: 19),
            title: Text(
              context.l10n.commonDelete,
              style: style.copyWith(color: errorColor),
            ),
          ),
        if (!desktop && ownerMid.isZero)
          ListTile(
            onTap: () {
              Navigator.of(context).pop();
              Pref.setBlackMid(item.mid.toInt());
              onDelete?.call();
              SmartDialog.showToast(context.l10n.commonBlockSucceeded);
              return;
            },
            minLeadingWidth: 0,
            leading: Icon(Icons.error_outline, color: errorColor, size: 19),
            title: Text(
              context.l10n.commonBlock,
              style: TextStyle(fontSize: 14, color: errorColor),
            ),
          )
        else
          ListTile(
            enabled: !ownerMid.isZero,
            onTap: () {
              Navigator.of(context).pop();

              final oid = item.oid;
              final rpid = item.id;

              autoWrapReportDialog(
                context,
                onRemove: onDelete,
                mid: () => item.mid.toInt(),
                ReportOptions.commentReport,
                withContent: ReportOptions.withContentReply,
                contentRequired: ReportOptions.contentRequiredReply,
                reportUrl:
                    'https://www.bilibili.com/h5/comment/report?oid=$oid&pageType=${item.type}&rpid=$rpid&platform=android&build=8430300&${ThemeUtils.themeUrl(colorScheme.isDark)}',
                (reasonType, reasonDesc, banUid) async {
                  final res = await ReplyHttp.report(
                    rpid: rpid,
                    oid: oid,
                    reasonType: reasonType,
                    reasonDesc: reasonDesc,
                    banUid: banUid,
                  );
                  if (res.isSuccess) {
                    onDelete?.call();
                  }
                  return res;
                },
              );
            },
            minLeadingWidth: 0,
            leading: Icon(
              Icons.error_outline,
              color: ownerMid.isZero ? theme.disabledColor : errorColor,
              size: 19,
            ),
            title: Text(
              context.l10n.commonReport,
              style: style.copyWith(
                color: ownerMid.isZero ? theme.disabledColor : errorColor,
              ),
            ),
          ),
        if (!desktop && replyLevel == 1 && !isSubReply && ownerMid == upMid)
          ListTile(
            onTap: () {
              Navigator.of(context).pop();
              onToggleTop?.call(item);
            },
            minLeadingWidth: 0,
            leading: const Icon(Icons.vertical_align_top, size: 19),
            title: Text(
              replyItem.replyControl.isUpTop
                  ? context.l10n.commonUnpin
                  : context.l10n.commonPin,
              style: style,
            ),
          ),
        ListTile(
          onTap: () {
            Navigator.of(context).pop();
            Utils.copyText(message);
          },
          minLeadingWidth: 0,
          leading: const Icon(Icons.copy_all_outlined, size: 19),
          title: Text(context.l10n.replyCopyAll, style: style),
        ),
        ListTile(
          onTap: () {
            Navigator.of(context).pop();
            showReplyCopyDialog(context, message, item.content.emotes);
          },
          minLeadingWidth: 0,
          leading: const Icon(Icons.copy_outlined, size: 19),
          title: Text(context.l10n.replyCopySelection, style: style),
        ),
        ListTile(
          onTap: () {
            Navigator.of(context).pop();
            SavePanel.show(item: item, content: _savedReply(item, false));
          },
          minLeadingWidth: 0,
          leading: const Icon(Icons.save_alt, size: 19),
          title: Text(context.l10n.replySaveComment, style: style),
        ),
        if (chain != null && chain.length > 1 && chain.last.id == item.id)
          ListTile(
            onTap: () {
              Navigator.of(context).pop();
              _saveChain(chain);
            },
            minLeadingWidth: 0,
            leading: const Icon(Icons.forum_outlined, size: 19),
            title: Text(
              '${context.l10n.replySaveComment} ${context.l10n.replyConversation}',
              style: style,
            ),
          ),
        if (historyBuilder == null)
          for (final action in LuaContextAction.comment(item))
            ListTile(
              onTap: () {
                Navigator.of(context).pop();
                action.invoke();
              },
              minLeadingWidth: 0,
              leading: const Icon(Icons.code_rounded, size: 19),
              title: Text(
                action.name,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        if (!desktop && (kDebugMode || item.mid == ownerMid))
          ListTile(
            onTap: () {
              Navigator.of(context).pop();
              onCheckReply?.call(item);
            },
            minLeadingWidth: 0,
            leading: const Icon(CustomIcons.shield_reply, size: 19),
            title: Text(context.l10n.replyCheckComment, style: style),
          ),
      ],
    );
    return SingleChildScrollView(child: panel);
  }
}

/// Keep expansion local to the body. A recycled list slot must not expand the
/// next comment or send a tap through to the surrounding reply action.
class _ReplyMessage extends StatefulWidget {
  const _ReplyMessage({
    required super.key,
    required this.primary,
    required this.style,
    required this.text,
    required this.maxLines,
  });

  final Color primary;
  final TextStyle style;
  final TextSpan text;
  final int? maxLines;

  @override
  State<_ReplyMessage> createState() => _ReplyMessageState();
}

class _ReplyMessageState extends State<_ReplyMessage> {
  bool _expanded = false;

  void _expand() => setState(() => _expanded = true);

  @override
  Widget build(BuildContext context) => TextMore.rich(
    widget.text,
    primary: widget.primary,
    style: widget.style,
    maxLines: _expanded ? null : widget.maxLines,
    onShowMore: _expanded || widget.maxLines == null ? null : _expand,
  );
}
