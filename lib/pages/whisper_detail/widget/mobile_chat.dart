import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/grpc/bilibili/im/type.pb.dart' show Msg, MsgType;
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/feed_back.dart';
import 'package:ex_piliplus/utils/share_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

bool isChatNotice(Msg message) =>
    const {10, 11, 13, 16, 18}.contains(message.msgType);

/// Session messages arrive newest first. Group consecutive senders, but
/// avoid joining a conversation across midnight or a pause in the exchange.
bool chatTimeBreak(Msg a, Msg? b) {
  if (b == null) return true;
  final seconds = a.timestamp.toInt();
  final previous = b.timestamp.toInt();
  return (seconds - previous).abs() >= 300 ||
      !DateUtils.isSameDay(
        DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
        DateTime.fromMillisecondsSinceEpoch(previous * 1000),
      );
}

bool sameChatGroup(Msg a, Msg? b) =>
    b != null &&
    !isChatNotice(a) &&
    !isChatNotice(b) &&
    a.senderUid == b.senderUid &&
    !chatTimeBreak(a, b);

class MobileChatBubble extends StatelessWidget {
  const MobileChatBubble({
    super.key,
    required this.message,
    required this.owner,
    required this.avatar,
    required this.child,
    required this.onAction,
    this.older,
    this.newer,
    this.text,
  });

  final Msg message;
  final Msg? older, newer;
  final bool owner;
  final Widget avatar, child;
  final String? text;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final joinedAbove = sameChatGroup(message, older);
    final joinedBelow = sameChatGroup(message, newer);
    final notice = isChatNotice(message);
    final photo =
        message.msgType == MsgType.EN_MSG_TYPE_PIC.value ||
        message.msgType == MsgType.EN_MSG_TYPE_CUSTOM_FACE.value;
    const round = Radius.circular(20);
    const joint = Radius.circular(7);
    final bubble = notice
        ? child
        : Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: owner
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.only(
                topLeft: !owner && joinedAbove ? joint : round,
                topRight: owner && joinedAbove ? joint : round,
                bottomLeft: !owner && joinedBelow ? joint : round,
                bottomRight: owner && joinedBelow ? joint : round,
              ),
            ),
            padding: photo
                ? EdgeInsets.zero
                : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: owner
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                child,
                if (message.msgStatus == 1 ||
                    (message.msgSource >= 8 && message.msgSource <= 11))
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    child: Text(
                      message.msgStatus == 1
                          ? context.l10n.messagesRecalled
                          : context.l10n.messagesAutoReply,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: owner
                            ? scheme.onPrimaryContainer
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          );
    return Column(
      children: [
        if (chatTimeBreak(message, older))
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 14),
            child: Text(
              DateFormatUtils.chatFormat(
                message.timestamp.toInt(),
                localizations: context.l10n,
              ),
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        Row(
          mainAxisAlignment: notice
              ? MainAxisAlignment.center
              : owner
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!owner && !notice)
              SizedBox(
                width: 42,
                child: joinedBelow
                    ? null
                    : Align(alignment: Alignment.centerLeft, child: avatar),
              ),
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: math.min(
                    440,
                    MediaQuery.sizeOf(context).width * (notice ? .9 : .76),
                  ),
                ),
                child: Builder(
                  builder: (anchor) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onLongPress: () => _showActions(anchor, bubble),
                    child: bubble,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _showActions(BuildContext context, Widget bubble) async {
    final value = text;
    if (value == null && onAction == null) return;
    final box = context.findRenderObject() as RenderBox;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final l10n = context.l10n;
    final effects = VisualEffects.read(context);
    feedBack();
    final action = await showGeneralDialog<VoidCallback>(
      context: context,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierDismissible: true,
      barrierColor: Colors.black26,
      transitionDuration: effects.duration(180),
      transitionBuilder: (_, animation, _, child) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          alignment: owner ? Alignment.centerRight : Alignment.centerLeft,
          scale: Tween(begin: .95, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          ),
          child: child,
        ),
      ),
      pageBuilder: (ctx, _, _) {
        Widget row(
          IconData icon,
          String name,
          VoidCallback callback, {
          bool destructive = false,
        }) => ListTile(
          leading: Icon(icon, size: 20),
          title: Text(name),
          minTileHeight: 46,
          textColor: destructive ? Theme.of(ctx).colorScheme.error : null,
          iconColor: destructive ? Theme.of(ctx).colorScheme.error : null,
          onTap: () => Navigator.pop(ctx, callback),
        );
        final actions = [
          if (value != null) ...[
            row(
              Icons.copy_rounded,
              l10n.commonCopy,
              () => Utils.copyText(value),
            ),
            row(
              Icons.text_fields_rounded,
              l10n.replyCopySelection,
              () => showGlassDialog<void>(
                context: context,
                builder: (_) => AlertDialog(
                  scrollable: true,
                  content: SelectableText(value),
                ),
              ),
            ),
            row(
              Icons.ios_share_rounded,
              l10n.commonShare,
              () => ShareUtils.shareText(value),
            ),
          ],
          if (onAction != null)
            row(
              owner ? Icons.undo_rounded : Icons.flag_outlined,
              owner ? l10n.messagesRecall : l10n.commonReport,
              onAction!,
              destructive: true,
            ),
        ];
        final inset = MediaQuery.viewPaddingOf(ctx);
        final screen = MediaQuery.sizeOf(ctx);
        final height = math.max(0.0, screen.height - inset.vertical - 32);
        final top = (rect.top - inset.top - 16).clamp(
          0.0,
          math.max(
            0.0,
            height -
                math.min(height * .42, rect.height) -
                actions.length * 52 -
                22,
          ),
        );
        return BackdropFilter(
          enabled: effects.blur,
          filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: owner ? Alignment.topRight : Alignment.topLeft,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: owner
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: top.toDouble()),
                      IgnorePointer(
                        child: HeroMode(
                          enabled: false,
                          child: Material(
                            type: MaterialType.transparency,
                            child: ClipRect(
                              child: SizedBox(
                                width: rect.width,
                                height: math.min(height * .42, rect.height),
                                child: OverflowBox(
                                  alignment: Alignment.topLeft,
                                  minHeight: rect.height,
                                  maxHeight: rect.height,
                                  child: bubble,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      GlassSurface(
                        child: Material(
                          type: MaterialType.transparency,
                          child: SizedBox(
                            width: 210,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: actions,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    if (context.mounted) action?.call();
  }
}
