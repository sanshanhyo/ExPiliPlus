import 'package:ex_piliplus/common/widgets/desktop_motion.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/badge.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/common/widgets/pendant_avatar.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/desktop_author_hover_card.dart';
import 'package:ex_piliplus/pages/member/widget/medal_widget.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/zan_grpc.dart';
import 'package:ex_piliplus/utils/bili_utils.dart';
import 'package:ex_piliplus/utils/danmaku_utils.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/global_data.dart';
import 'package:material_ui/material_ui.dart';

/// A single desktop comment. Its child thread lives outside the hover/focus
/// region so hovering a child does not reveal the parent's controls as well.
class DesktopReplyLayout extends StatefulWidget {
  const DesktopReplyLayout({
    super.key,
    required this.reply,
    required this.nested,
    required this.isOwner,
    required this.divider,
    required this.onAuthor,
    required this.onMore,
    required this.content,
    this.onToggle,
    this.onRespond,
    this.thread,
  });

  final ReplyInfo reply;
  final bool nested;
  final bool isOwner;
  final bool divider;
  final VoidCallback onAuthor;
  final FutureOr<void> Function() onMore;
  final VoidCallback? onToggle;
  final VoidCallback? onRespond;
  final Widget content;
  final Widget? thread;

  // The text selection recognizer can win the gesture before the row InkWell.
  // Route both through the same highlight and menu.
  static void showMoreFromBody(BuildContext context) {
    context.findAncestorStateOfType<_DesktopReplyLayoutState>()?._showMore();
  }

  @override
  State<DesktopReplyLayout> createState() => _DesktopReplyLayoutState();
}

class _DesktopReplyLayoutState extends State<DesktopReplyLayout> {
  // Scrolling under a stationary mouse generates enter/exit events on every
  // row. Keep that work out of the author, badges and rich comment subtree.
  final _actionsVisible = ValueNotifier(false);
  ValueNotifier<bool>? _scrolling;
  bool _hover = false;
  bool _focus = false;
  final _pressed = ValueNotifier(false);
  bool _menuOpen = false;

  Future<void> _showMore() async {
    if (_menuOpen) return;
    _menuOpen = true;
    _pressed.value = true;
    try {
      await widget.onMore();
    } finally {
      _menuOpen = false;
      if (mounted) _pressed.value = false;
    }
  }

  void _onHighlightChanged(bool pressed) {
    if (!_menuOpen && mounted) _pressed.value = pressed;
  }

  void _updateActions() {
    _actionsVisible.value = _focus || (_hover && _scrolling?.value != true);
  }

  void _hoverChanged(bool value) {
    _hover = value;
    _scrolling?.removeListener(_updateActions);
    _scrolling = value
        ? Scrollable.maybeOf(
            context,
            axis: Axis.vertical,
          )?.position.isScrollingNotifier
        : null;
    _scrolling?.addListener(_updateActions);
    _updateActions();
  }

  @override
  void dispose() {
    _scrolling?.removeListener(_updateActions);
    _pressed.dispose();
    _actionsVisible.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nested = widget.nested;
    final colors = ColorScheme.of(context);
    final size = nested ? 26.0 : 35.0;
    final gap = nested ? 8.0 : 10.0;
    final reply = widget.reply;
    final mid = ReplyGrpc.authorMid(reply);
    final member = reply.member;
    final basic = reply.memberV2.basic;
    final face = member.face.isNotEmpty ? member.face : basic.face;
    final name = member.name.isNotEmpty ? member.name : basic.name;
    final avatar = face.isEmpty
        ? Icon(Icons.account_circle_outlined, size: size, color: colors.outline)
        : PendantAvatar(
            face,
            size: size,
            badgeSize: nested ? 9 : 11,
            vipStatus: member.vipStatus.toInt(),
            officialType: member.hasOfficialVerifyType()
                ? member.officialVerifyType.toInt()
                : null,
            pendantImage: member.hasGarbPendantImage()
                ? member.garbPendantImage
                : null,
          );
    final control = reply.replyControl;
    final labels = <String>{
      for (final label in control.cardLabels)
        if (label.textContent.trim().isNotEmpty) label.textContent.trim(),
      if (control.chargedDesc.trim().isNotEmpty) control.chargedDesc.trim(),
    };
    if (control.upLike && control.cardLabels.isEmpty) {
      labels.add(context.l10n.replyDesktopUploaderLiked);
    }

    // Paint above the whole row, including opaque picture and thread surfaces.
    // The thread keeps its own gesture and hover boundaries.
    return ValueListenableBuilder<bool>(
      valueListenable: _pressed,
      builder: (context, pressed, child) => TweenAnimationBuilder<double>(
        tween: Tween(end: pressed ? .10 : .0),
        duration: DesktopMotion.durationOf(
          context,
          pressed ? DesktopMotion.enter : DesktopMotion.exit,
        ),
        curve: DesktopMotion.curve,
        builder: (context, alpha, child) => DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            color: alpha == 0
                ? null
                : colors.onSurface.withValues(alpha: alpha),
            borderRadius: BorderRadius.circular(8),
          ),
          child: child,
        ),
        child: child,
      ),
      child: Padding(
        padding: nested
            ? EdgeInsets.zero
            : const EdgeInsets.symmetric(horizontal: 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MouseRegion(
              onEnter: (_) => _hoverChanged(true),
              onExit: (_) => _hoverChanged(false),
              child: Focus(
                canRequestFocus: false,
                onFocusChange: (value) {
                  _focus = value;
                  _updateActions();
                },
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: widget.onToggle,
                    onLongPress: _showMore,
                    onSecondaryTap: _showMore,
                    onHighlightChanged: _onHighlightChanged,
                    highlightColor: Colors.transparent,
                    splashFactory: NoSplash.splashFactory,
                    hoverColor: Colors.transparent,
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: nested ? 8 : 14,
                        bottom: nested ? 7 : 10,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: mid > 0
                                ? DesktopAuthorHoverCard(
                                    mid: mid,
                                    name: name,
                                    face: face,
                                    child: InkWell(
                                      onTap: widget.onAuthor,
                                      customBorder: const CircleBorder(),
                                      child: avatar,
                                    ),
                                  )
                                : avatar,
                          ),
                          SizedBox(width: gap),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _header(context, name, mid),
                                SizedBox(height: nested ? 3 : 5),
                                widget.content,
                                if (labels.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 5),
                                    child: Wrap(
                                      spacing: 8,
                                      runSpacing: 3,
                                      children: [
                                        for (final label in labels)
                                          Text(
                                            label,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              height: 1.3,
                                              color: colors.primary,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                      ],
                                    ),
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
            ),
            if (widget.thread case final thread?)
              Padding(
                padding: EdgeInsets.only(left: size + gap, bottom: 13),
                child: thread,
              ),
            if (widget.divider && !nested)
              Divider(
                height: 1,
                thickness: .6,
                color: colors.outlineVariant.withValues(alpha: .46),
              ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, String name, int mid) {
    final colors = ColorScheme.of(context);
    final reply = widget.reply;
    final member = reply.member;
    final basic = reply.memberV2.basic;
    final date = DateFormatUtils.dateFormat(
      reply.ctime.toInt(),
      localizations: context.l10n,
    );
    final location = reply.replyControl.location;
    final timestamp = location.isEmpty ? date : '$date · $location';
    final isOwner = widget.isOwner && mid > 0;
    final nested = widget.nested;
    return ZanButtonGrpc(
      replyItem: reply,
      desktopHeader: (like, dislike) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => Row(
              children: [
                Expanded(
                  child: Row(
                    spacing: 5,
                    children: [
                      Flexible(
                        flex: 3,
                        child: InkWell(
                          onTap: mid > 0 ? widget.onAuthor : null,
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: nested ? 13 : 14,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurface,
                            ),
                          ),
                        ),
                      ),
                      if (member.hasLevel() || basic.hasLevel())
                        BiliUtils.levelPicture(
                          (member.hasLevel() ? member.level : basic.level)
                              .toInt(),
                          isSeniorMember: member.isSeniorMember == 1,
                          height: 10,
                        ),
                      if (isOwner)
                        const PBadge(
                          text: 'UP',
                          isStack: false,
                          size: .small,
                          fontSize: 9,
                          textScaleFactor: 1,
                        )
                      else if (member.hasFansMedalLevel() &&
                          GlobalData().showMedal)
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: MedalWidget(
                              medalName: member.fansMedalName,
                              level: member.fansMedalLevel.toInt(),
                              backgroundColor: DmUtils.decimalToColor(
                                member.fansMedalColor.toInt(),
                              ),
                              nameColor: DmUtils.decimalToColor(
                                member.fansMedalColorName.toInt(),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * .39,
                  ),
                  child: like,
                ),
              ],
            ),
          ),
          SizedBox(
            height: math.max(
              22,
              MediaQuery.textScalerOf(context).scale(12) * 1.4,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Tooltip(
                    message: timestamp,
                    child: Text(
                      timestamp,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: nested ? 11 : 11.5,
                        height: 1.3,
                        color: colors.onSurfaceVariant.withValues(alpha: .74),
                      ),
                    ),
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: _actionsVisible,
                  builder: (context, active, _) => !active
                      ? const SizedBox.shrink()
                      : DesktopMotionEntrance(
                          alignment: Alignment.centerRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (widget.onRespond != null)
                                _icon(
                                  context.l10n.commonReply,
                                  Icons.reply_rounded,
                                  widget.onRespond!,
                                ),
                              dislike,
                              _icon(
                                context.l10n.commonSeeMore,
                                Icons.more_horiz_rounded,
                                _showMore,
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _icon(String tooltip, IconData icon, VoidCallback action) =>
      IconButton(
        tooltip: tooltip,
        icon: Icon(icon, size: 16),
        color: ColorScheme.of(context).onSurfaceVariant,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 27, height: 22),
        onPressed: action,
      );
}
