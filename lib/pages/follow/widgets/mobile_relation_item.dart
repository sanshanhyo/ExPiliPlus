import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/pendant_avatar.dart';
import 'package:ex_piliplus/http/member.dart';
import 'package:ex_piliplus/http/user.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models_new/follow/list.dart';
import 'package:ex_piliplus/pages/group_panel/view.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/feed_back.dart';
import 'package:ex_piliplus/utils/request_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

enum _RelationAction {
  profile,
  message,
  copy,
  follow,
  priority,
  group,
  remove,
  block,
}

class MobileRelationItem extends StatefulWidget {
  const MobileRelationItem({
    super.key,
    required this.item,
    required this.isOwner,
    this.isFan = false,
    this.onRemoveFan,
    this.onChanged,
    this.onOpen,
    this.trailing,
  });

  final FollowItemModel item;
  final bool isOwner, isFan;
  final Widget? trailing;
  final VoidCallback? onChanged, onOpen;

  /// The caller owns the follower removal confirmation and updates the list.
  final VoidCallback? onRemoveFan;

  @override
  State<MobileRelationItem> createState() => _MobileRelationItemState();
}

class _MobileRelationItemState extends State<MobileRelationItem> {
  bool _busy = false;
  FollowItemModel get item => widget.item;
  bool get _mutual => item.attribute == 4 || item.attribute == 6;
  bool get _blocked => item.attribute == 128;
  bool get _priority => item.special || item.attribute == -10;
  // In a followers response a one-way relation points towards the list owner.
  bool get _following =>
      !_blocked && (widget.isFan ? _mutual || _priority : item.attribute != -1);
  bool get _self => item.mid == Accounts.main.mid;
  String get _name =>
      item.uname?.isNotEmpty == true ? item.uname! : '${item.mid}';

  void _open() {
    if (widget.onOpen case final open?) {
      open();
    } else {
      feedBack();
      Get.toNamed('/member?mid=${item.mid}');
    }
  }

  String get _relationLabel {
    final l = context.l10n;
    if (_blocked) return l.memberBlocked;
    if (_priority) return l.memberSpecialFollow;
    if (_mutual) return l.followActionMutual;
    if (_following) return l.followActionFollowing;
    if (widget.isFan) return l.followActionBack;
    return l.followActionFollow;
  }

  Future<void> _showMenu(Offset position) async {
    if (_busy) return;
    final l = context.l10n;
    final selected = item;
    final own = widget.isOwner && !_self;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final offset = overlay.globalToLocal(position);
    final error = ColorScheme.of(context).error;
    final account = Accounts.main;
    PopupMenuItem<_RelationAction> entry(
      _RelationAction action,
      IconData icon,
      String title, {
      bool danger = false,
    }) {
      final color = danger ? error : null;
      return PopupMenuItem(
        value: action,
        child: Row(
          spacing: 12,
          children: [
            Icon(icon, size: 20, color: color),
            Flexible(
              child: Text(title, style: TextStyle(color: color)),
            ),
          ],
        ),
      );
    }

    final action = await showGlassMenu<_RelationAction>(
      context: context,
      position: RelativeRect.fromSize(offset & const Size(1, 1), overlay.size),
      items: [
        entry(.profile, Icons.person_outline_rounded, l.liveGoToUserProfile),
        if (!_self && account.isLogin)
          entry(
            .message,
            Icons.mail_outline_rounded,
            l.settingsUnreadPrivateMessages,
          ),
        entry(.copy, Icons.copy_rounded, '${l.commonCopy} UID'),
        if (own) ...[
          const PopupMenuDivider(),
          if (_following) ...[
            entry(
              .priority,
              _priority ? Icons.star_rounded : Icons.star_border_rounded,
              _priority ? l.followRemovePriority : l.followAddPriority,
            ),
            entry(.group, Icons.folder_outlined, l.followSetGroup),
            entry(
              .follow,
              Icons.person_remove_outlined,
              l.followUnfollow,
              danger: true,
            ),
          ] else if (!_blocked)
            entry(.follow, Icons.person_add_alt_rounded, _relationLabel),
          if (widget.isFan && widget.onRemoveFan != null)
            entry(
              .remove,
              Icons.remove_circle_outline_rounded,
              l.memberRemoveFollower,
              danger: true,
            ),
          entry(
            .block,
            Icons.block_rounded,
            _blocked ? l.memberRemoveFromBlocked : l.memberAddToBlocked,
            danger: !_blocked,
          ),
        ],
      ],
    );
    if (!mounted ||
        action == null ||
        item != selected ||
        account != Accounts.main) {
      return;
    }
    switch (action) {
      case .profile:
        _open();
      case .copy:
        await Utils.copyText('${item.mid}');
      case .message:
        Get.toNamed(
          '/whisperDetail',
          arguments: {
            'talkerId': item.mid,
            'name': _name,
            'face': item.face,
            'mid': item.mid,
            'isLive': false,
          },
        );
      case .remove:
        widget.onRemoveFan?.call();
      default:
        await _update(action);
    }
  }

  Future<void> _update(_RelationAction action) async {
    if (_busy || _self || !widget.isOwner) return;
    final l = context.l10n;
    final account = Accounts.main;
    if (!account.isLogin) {
      SmartDialog.showToast(l.accountPleaseSignIn);
      return;
    }
    final target = item;
    bool current() => mounted && target == item && account == Accounts.main;
    final following = _following;
    final blocked = _blocked;
    if (action == .block || (action == .follow && following)) {
      final confirm = await showConfirmDialog(
        context: context,
        title: Text(
          action == .block
              ? (blocked ? l.memberUnblockConfirm : l.memberBlockConfirm)
              : '${l.followUnfollow} · $_name',
        ),
      );
      if (!confirm || !current()) return;
    }
    if (!mounted || _busy) return;
    setState(() => _busy = true);
    try {
      switch (action) {
        case .follow:
          if (!following) {
            await RequestUtils.actionRelationMod(
              context: context,
              mid: target.mid,
              isFollow: false,
              afterMod: (_) {
                if (!current()) return;
                target.attribute = widget.isFan ? 6 : 2;
                widget.onChanged?.call();
              },
            );
            return;
          }
          final response = await VideoHttp.relationMod(
            mid: target.mid,
            act: 2,
            reSrc: 11,
          );
          if (!current()) return;
          if (!response.isSuccess) return await response.toast();
          target
            ..attribute = -1
            ..special = false;
          SmartDialog.showToast(l.followUnfollowSucceeded);
        case .priority:
          final add = !_priority;
          final response = await MemberHttp.specialAction(
            fid: target.mid,
            isAdd: add,
          );
          if (!current()) return;
          if (!response.isSuccess) return await response.toast();
          target.special = add;
          if (target.attribute == -10) target.attribute = 2;
          SmartDialog.showToast(
            add ? l.followPriorityAdded : l.followPriorityRemoved,
          );
        case .group:
          final response = await UserHttp.userRelation(target.mid);
          if (!mounted || !current()) return;
          if (!response.isSuccess) return await response.toast();
          final tags = await showGlassSheet<Set<int>>(
            context: context,
            useSafeArea: true,
            isScrollControlled: true,
            builder: (context) => DraggableScrollableSheet(
              initialChildSize: .72,
              expand: false,
              builder: (_, scroll) => GroupPanel(
                mid: target.mid,
                tags: response.data.tag,
                scrollController: scroll,
              ),
            ),
          );
          if (!current() || tags == null) return;
          target.special = tags.contains(-10);
        case .block:
          final response = await VideoHttp.relationMod(
            mid: target.mid,
            act: blocked ? 6 : 5,
            reSrc: 11,
          );
          if (!current()) return;
          if (!response.isSuccess) return await response.toast();
          target
            ..attribute = blocked ? -1 : 128
            ..special = false;
        default:
          return;
      }
      widget.onChanged?.call();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _button(ColorScheme colors) {
    final accent = !_following && !_blocked;
    final fg = accent || _priority ? colors.primary : colors.onSurface;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 112, minHeight: 44),
      child: Builder(
        builder: (buttonContext) => TextButton(
          onPressed: _busy
              ? null
              : () {
                  if (accent) {
                    _update(.follow);
                  } else {
                    final box = buttonContext.findRenderObject()! as RenderBox;
                    _showMenu(box.localToGlobal(Offset(0, box.size.height)));
                  }
                },
          style: TextButton.styleFrom(
            foregroundColor: fg,
            minimumSize: const Size(72, 34),
            padding: const EdgeInsets.symmetric(horizontal: 13),
            backgroundColor: (accent ? colors.primary : colors.onSurface)
                .withValues(alpha: accent ? .14 : .056),
            side: BorderSide(color: fg.withValues(alpha: .13), width: .7),
            shape: const StadiumBorder(),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          child: _busy
              ? const SizedBox.square(dimension: 16, child: GlassMotion.ring())
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 3,
                  children: [
                    if (_priority)
                      const Icon(Icons.star_rounded, size: 15)
                    else if (accent)
                      const Icon(Icons.add_rounded, size: 15),
                    Flexible(
                      child: Text(
                        _relationLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final sign = item.sign?.trim();
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: _open,
        onLongPress: () {
          final box = context.findRenderObject()! as RenderBox;
          _showMenu(
            box.localToGlobal(
              Offset(box.size.width * .46, box.size.height * .54),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              PendantAvatar(
                item.face,
                size: 52,
                badgeSize: 16,
                officialType: item.officialVerify?.type,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: colors.outlineVariant.withValues(alpha: .34),
                        width: .6,
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 52),
                      child: Row(
                        spacing: 8,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              spacing: 4,
                              children: [
                                Text(
                                  _name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 16,
                                  ),
                                ),
                                if (sign != null && sign.isNotEmpty)
                                  Text(
                                    sign,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (widget.trailing case final trailing?)
                            trailing
                          else if (widget.isOwner && !_self)
                            _button(colors),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MobileSharedFollowing extends StatelessWidget {
  const MobileSharedFollowing({
    super.key,
    required this.items,
    required this.onTap,
    this.total,
  });
  final List<FollowItemModel> items;
  final VoidCallback onTap;
  final int? total;

  @override
  Widget build(BuildContext context) {
    final preview = items.take(3).toList();
    if (preview.isEmpty) return const SizedBox.shrink();
    final colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      child: GlassSurface(
        level: GlassLevel.light,
        radius: 18,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                spacing: 10,
                children: [
                  SizedBox(
                    width: 32 + (preview.length - 1) * 22.0,
                    height: 32,
                    child: Stack(
                      children: [
                        for (var i = 0; i < preview.length; i++)
                          PositionedDirectional(
                            start: i * 22.0,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: colors.surface,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(2),
                                child: PendantAvatar(preview[i].face, size: 28),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Text(
                      context.l10n.followShared,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (total != null) Text(total!.toString()),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
