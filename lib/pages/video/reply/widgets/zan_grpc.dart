import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:ex_piliplus/http/reply.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/feed_back.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

class ZanButtonGrpc extends StatelessWidget {
  const ZanButtonGrpc({
    super.key,
    required this.replyItem,
    this.desktopHeader,
  });

  final ReplyInfo replyItem;
  final Widget Function(Widget like, Widget dislike)? desktopHeader;

  Future<void> onHateReply(
    BuildContext context, {
    required bool isLike,
    required bool isDislike,
  }) async {
    final l10n = context.l10n;
    feedBack();
    final int oid = replyItem.oid.toInt();
    final int rpid = replyItem.id.toInt();
    final int action = isDislike ? 0 : 1;
    final res = await ReplyHttp.hateReply(
      type: replyItem.type.toInt(),
      action: action,
      oid: oid,
      rpid: rpid,
    );
    // SmartDialog.dismiss();
    if (res.isSuccess) {
      SmartDialog.showToast(
        isDislike
            ? l10n.replyRemoveDislikeSucceeded
            : l10n.replyDislikeSucceeded,
      );
      if (isDislike) {
        replyItem.replyControl.action = $fixnum.Int64.ZERO;
      } else {
        if (isLike) replyItem.like -= $fixnum.Int64.ONE;
        replyItem.replyControl.action = $fixnum.Int64.TWO;
      }
      if (context.mounted) {
        (context as Element).markNeedsBuild();
      }
    } else {
      res.toast();
    }
  }

  // 评论点赞
  Future<void> onLikeReply(
    BuildContext context, {
    required bool isLike,
    required bool isDislike,
  }) async {
    final l10n = context.l10n;
    feedBack();
    final int oid = replyItem.oid.toInt();
    final int rpid = replyItem.id.toInt();
    // 1 已点赞 2 不喜欢 0 未操作
    final int action = isLike ? 0 : 1;
    final res = await ReplyHttp.likeReply(
      type: replyItem.type.toInt(),
      oid: oid,
      rpid: rpid,
      action: action,
    );
    if (res.isSuccess) {
      SmartDialog.showToast(
        isLike ? l10n.replyUnlikeSucceeded : l10n.replyLikeSucceeded,
      );
      if (isLike) {
        replyItem
          ..like -= $fixnum.Int64.ONE
          ..replyControl.action = $fixnum.Int64.ZERO;
      } else {
        replyItem
          ..like += $fixnum.Int64.ONE
          ..replyControl.action = $fixnum.Int64.ONE;
      }
      if (context.mounted) {
        (context as Element).markNeedsBuild();
      }
    } else {
      res.toast();
    }
  }

  static void _toastNotLogin(BuildContext context) {
    SmartDialog.showToast(context.l10n.accountSignInFirst);
  }

  @override
  Widget build(BuildContext context) {
    final isLogin = Accounts.main.isLogin;
    final ThemeData theme = Theme.of(context);
    late bool isProcessing = false;
    final action = replyItem.replyControl.action;
    final isLike = action == $fixnum.Int64.ONE;
    final isDislike = action == $fixnum.Int64.TWO;
    final outline = theme.colorScheme.outline;
    final primary = theme.colorScheme.primary;
    final ButtonStyle style = TextButton.styleFrom(
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );

    @pragma('vm:prefer-inline')
    Future<void> wrapProcessing(
      Future<void> Function(
        BuildContext context, {
        required bool isLike,
        required bool isDislike,
      })
      onLikeOrDislike,
    ) async {
      if (isProcessing) return;
      isProcessing = true;
      await onLikeOrDislike(context, isLike: isLike, isDislike: isDislike);
      isProcessing = false;
    }

    if (desktopHeader case final builder?) {
      return builder(
        TextButton(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            minimumSize: const Size(28, 22),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            foregroundColor: isLike ? primary : outline,
          ),
          onPressed: isLogin
              ? () => wrapProcessing(onLikeReply)
              : () => _toastNotLogin(context),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 5,
              children: [
                Icon(
                  Icons.thumb_up_rounded,
                  size: 15,
                  color: isLike ? primary : outline.withValues(alpha: .8),
                  semanticLabel: isLike
                      ? context.l10n.commonLiked
                      : context.l10n.commonLike,
                ),
                Text(
                  NumUtils.numFormat(replyItem.like.toInt()),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: isDislike
              ? context.l10n.commonDisliked
              : context.l10n.commonDislike,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 27, height: 22),
          icon: Icon(
            isDislike ? Icons.thumb_down_rounded : Icons.thumb_down_outlined,
            size: 14,
            color: isDislike ? primary : theme.colorScheme.onSurfaceVariant,
          ),
          onPressed: isLogin
              ? () => wrapProcessing(onHateReply)
              : () => _toastNotLogin(context),
        ),
      );
    }
    final dislike = SizedBox(
      height: 32,
      child: TextButton(
        style: const ButtonStyle(
          visualDensity: .compact,
          tapTargetSize: .shrinkWrap,
          padding: WidgetStatePropertyAll(.zero),
          minimumSize: WidgetStatePropertyAll(.square(40)),
        ),
        onPressed: isLogin
            ? () => wrapProcessing(onHateReply)
            : () => _toastNotLogin(context),
        child: Icon(
          isDislike
              ? FontAwesomeIcons.solidThumbsDown
              : FontAwesomeIcons.thumbsDown,
          size: 16,
          color: isDislike ? primary : outline,
          semanticLabel: isDislike
              ? context.l10n.commonDisliked
              : context.l10n.commonDislike,
        ),
      ),
    );
    final like = SizedBox(
      height: 32,
      child: TextButton(
        style: style,
        onPressed: isLogin
            ? () => wrapProcessing(onLikeReply)
            : () => _toastNotLogin(context),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(
              isLike
                  ? FontAwesomeIcons.solidThumbsUp
                  : FontAwesomeIcons.thumbsUp,
              size: 16,
              color: isLike ? primary : outline,
              semanticLabel: isLike
                  ? context.l10n.commonLiked
                  : context.l10n.commonLike,
            ),
            Text(
              NumUtils.numFormat(replyItem.like.toInt()),
              style: TextStyle(
                color: isLike ? primary : outline,
                fontSize: theme.textTheme.labelSmall!.fontSize,
              ),
            ),
          ],
        ),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [dislike, like],
    );
  }
}
