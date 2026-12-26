import 'package:ex_piliplus/common/widgets/mobile_author_follow.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/models/common/image_type.dart';
import 'package:ex_piliplus/pages/follow/mobile_relations.dart';
import 'package:ex_piliplus/pages/video/widgets/mobile_video_details.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

/// Keep the live surface independent of the room palette and chat rebuilds.
class LiveMobileAnchor extends StatelessWidget {
  const LiveMobileAnchor({
    super.key,
    required this.uid,
    required this.name,
    required this.avatar,
    required this.title,
    required this.cover,
    required this.stats,
    required this.more,
    required this.onProfile,
    required this.onBack,
    this.follow,
  });

  final int? uid;
  final String name, title, cover;
  final String? avatar;
  final Widget stats, more;
  final Widget? follow;
  final VoidCallback? onProfile;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return VideoCoverTint(
      cover: cover,
      child: Stack(
        children: [
          const Positioned.fill(child: VideoCoverFade()),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 6, 2, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 46,
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: context.l10n.commonBack,
                        icon: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          size: 19,
                        ),
                        onPressed: onBack,
                      ),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: onProfile,
                          child: Row(
                            children: [
                              if (avatar?.isNotEmpty ?? false) ...[
                                NetworkImgLayer(
                                  width: 36,
                                  height: 36,
                                  src: avatar,
                                  type: ImageType.avatar,
                                ),
                                const SizedBox(width: 9),
                              ],
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: colors.onSurface,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                    Flexible(
                                      child: DefaultTextStyle(
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: colors.onSurfaceVariant,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        child: stats,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (follow != null)
                        follow!
                      else if (uid != null &&
                          uid! > 0 &&
                          uid != Accounts.main.mid)
                        MobileAuthorFollow(key: ValueKey(uid), uid: uid!),
                      more,
                    ],
                  ),
                ),
                if (title.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 5, 14, 0),
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.25,
                        color: colors.onSurface,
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
}

class LiveMobileConversation extends StatefulWidget {
  const LiveMobileConversation({
    super.key,
    required this.chat,
    required this.rank,
    required this.like,
    this.superChat,
    required this.onPage,
    this.initialPage = 0,
  });
  final Widget chat, rank, like;
  final Widget? superChat;
  final ValueChanged<int> onPage;
  final int initialPage;

  @override
  State<LiveMobileConversation> createState() => _LiveMobileConversationState();
}

class _LiveMobileConversationState extends State<LiveMobileConversation>
    with SingleTickerProviderStateMixin {
  TabController? _tabs;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tabs ??= TabController(
      length: widget.superChat == null ? 1 : 2,
      vsync: this,
      initialIndex: widget.superChat == null ? 0 : widget.initialPage,
      animationDuration: VisualEffects.of(context).duration(220),
    )..addListener(_changed);
  }

  void _changed() => widget.onPage(_tabs!.index);

  @override
  void dispose() {
    _tabs?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    return LayoutBuilder(
      builder: (_, box) {
        final showBar = box.maxHeight >= 98;
        return Column(
          children: [
            if (showBar)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 3, 6, 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: widget.superChat == null
                            ? Text(
                                text.liveRoomChat,
                                maxLines: 1,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 214,
                                  maxHeight: 40,
                                ),
                                child: GlassSurface(
                                  level: GlassLevel.light,
                                  child: MobileRelationTabs(
                                    controller: _tabs!,
                                    firstLabel: text.liveRoomChat,
                                    secondLabel: text.liveRoomSuperChat,
                                  ),
                                ),
                              ),
                      ),
                    ),
                    widget.like,
                    widget.rank,
                  ],
                ),
              ),
            Expanded(
              child: widget.superChat == null
                  ? widget.chat
                  : TabBarView(
                      controller: _tabs!,
                      children: [widget.chat, widget.superChat!],
                    ),
            ),
          ],
        );
      },
    );
  }
}
