import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/selection_text.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/models/common/pgc_review_type.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_review/list.dart';
import 'package:ex_piliplus/pages/member/widget/mobile_member_shell.dart';
import 'package:ex_piliplus/utils/bili_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:material_ui/material_ui.dart';

class MobileReviewTabs extends StatelessWidget {
  const MobileReviewTabs({
    super.key,
    required this.controller,
    required this.onReselect,
    required this.onWrite,
  });
  final TabController controller;
  final ValueChanged<int> onReselect;
  final ValueChanged<PgcReviewType> onWrite;
  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final effects = VisualEffects.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 250),
                child: TabBar(
                  controller: controller,
                  dividerHeight: 0,
                  indicator: MobileProfileIndicator(
                    const AlwaysStoppedAnimation(1.0),
                    colors.onSurface,
                    !effects.blur || MediaQuery.highContrastOf(context),
                  ),
                  indicatorAnimation: effects.reduced
                      ? TabIndicatorAnimation.linear
                      : TabIndicatorAnimation.elastic,
                  indicatorSize: TabBarIndicatorSize.tab,
                  labelColor: colors.onSurface,
                  unselectedLabelColor: colors.onSurfaceVariant,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 8),
                  labelStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 15,
                  ),
                  tabs: [
                    for (final type in PgcReviewType.values)
                      Tab(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(type.localizedLabel(context.l10n)),
                        ),
                      ),
                  ],
                  onTap: (index) {
                    if (!controller.indexIsChanging) onReselect(index);
                  },
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final type = PgcReviewType.values[controller.index];
              return IconButton.filledTonal(
                tooltip: type == PgcReviewType.long
                    ? context.l10n.reviewWriteLong
                    : context.l10n.reviewWriteShort,
                onPressed: () => onWrite(type),
                icon: const Icon(Icons.edit_outlined, size: 20),
              );
            },
          ),
        ],
      ),
    );
  }
}

class MobileReviewRow extends StatelessWidget {
  const MobileReviewRow({
    super.key,
    required this.item,
    required this.long,
    this.open,
    this.author,
    this.more,
    this.like,
    this.dislike,
  });
  final PgcReviewItemModel item;
  final bool long;
  final VoidCallback? open, author, more, like, dislike;
  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final user = item.author;
    final liked = item.stat?.liked == 1;
    final disliked = item.stat?.disliked == 1;
    final body = item.content ?? '';
    final authorName = Text(
      user?.uname ?? '',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: 14,
        color: (user?.vip?.status ?? 0) > 0 && user?.vip?.type == 2
            ? colors.vipColor
            : colors.onSurface,
      ),
    );
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: open,
        onLongPress: more,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (long && item.title?.isNotEmpty == true)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    item.title!,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700, height: 1.35),
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: author,
                      borderRadius: BorderRadius.circular(14),
                      child: Row(
                        children: [
                          if (user?.avatar?.isNotEmpty == true)
                            NetworkImgLayer(
                              width: 34,
                              height: 34,
                              src: user!.avatar,
                              type: .avatar,
                            )
                          else
                            CircleAvatar(
                              radius: 17,
                              backgroundColor: colors.surfaceContainerHighest,
                              child: Icon(
                                Icons.person_outline_rounded,
                                size: 18,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(child: authorName),
                                    if (user?.level case final level?) ...[
                                      const SizedBox(width: 4),
                                      BiliUtils.levelPicture(level, height: 11),
                                    ],
                                  ],
                                ),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 2,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (item.pushTimeStr?.isNotEmpty == true)
                                      Text(
                                        item.pushTimeStr!,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    if (item.score > 0)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          for (var i = 0; i < 5; i++)
                                            Icon(
                                              i < item.score
                                                  ? Icons.star_rounded
                                                  : Icons.star_outline_rounded,
                                              size: 15,
                                              color: i < item.score
                                                  ? colors.primary
                                                  : colors.outline,
                                            ),
                                        ],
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
                  if (more != null)
                    IconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .moreButtonTooltip,
                      onPressed: more,
                      icon: const Icon(Icons.more_horiz_rounded, size: 20),
                    ),
                ],
              ),
              Padding(
                padding: EdgeInsets.only(top: 9, left: long ? 0 : 44),
                child: long
                    ? Text(
                        body,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 15,
                          height: 1.5,
                        ),
                      )
                    : SelectionText(
                        body,
                        style: const TextStyle(fontSize: 15, height: 1.55),
                      ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (!long)
                    IconButton(
                      onPressed: dislike,
                      icon: Icon(
                        disliked
                            ? Icons.thumb_down_rounded
                            : Icons.thumb_down_outlined,
                        size: 17,
                        color: disliked
                            ? colors.primary
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  TextButton.icon(
                    onPressed: like,
                    style: TextButton.styleFrom(
                      foregroundColor: liked
                          ? colors.primary
                          : colors.onSurfaceVariant,
                      disabledForegroundColor: colors.onSurfaceVariant,
                    ),
                    icon: Icon(
                      liked ? Icons.thumb_up_rounded : Icons.thumb_up_outlined,
                      size: 17,
                    ),
                    label: Text(
                      NumUtils.numFormat(
                        item.stat?.likes ?? 0,
                        locale: Localizations.localeOf(context),
                      ),
                    ),
                  ),
                  if (long)
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 19,
                      color: colors.outline,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MobileReviewEditor extends StatelessWidget {
  const MobileReviewEditor({
    super.key,
    required this.name,
    required this.score,
    required this.onScore,
    required this.controller,
    required this.share,
    required this.onShare,
    required this.onPost,
    required this.editing,
  });
  final String name;
  final int score;
  final bool share, editing;
  final ValueChanged<int> onScore;
  final ValueChanged<bool> onShare;
  final TextEditingController controller;
  final VoidCallback? onPost;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final l10n = context.l10n;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton.filledTonal(
                    tooltip: l10n.commonClose,
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.close_rounded, size: 19),
                  ),
                  Expanded(
                    child: Text(
                      name,
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      void select(double dx) => onScore(
                        (dx * 5 / constraints.maxWidth).floor().clamp(0, 4) + 1,
                      );
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragUpdate: (d) =>
                            select(d.localPosition.dx),
                        child: Row(
                          textDirection: TextDirection.ltr,
                          children: [
                            for (var i = 1; i <= 5; i++)
                              Expanded(
                                child: IconButton(
                                  onPressed: () => onScore(i),
                                  isSelected: i <= score,
                                  tooltip: '$i / 5',
                                  padding: EdgeInsets.zero,
                                  icon: Icon(
                                    i <= score
                                        ? Icons.star_rounded
                                        : Icons.star_outline_rounded,
                                    color: i <= score
                                        ? colors.primary
                                        : colors.outline,
                                    size: 36,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
              if (score > 0)
                Text(
                  switch (score) {
                    1 => l10n.reviewRatingAwful,
                    2 => l10n.reviewRatingPoor,
                    3 => l10n.reviewRatingOkay,
                    4 => l10n.reviewRatingGreat,
                    _ => l10n.reviewRatingExcellent,
                  },
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                minLines: 3,
                maxLines: 5,
                maxLength: 100,
                decoration: glassInput(
                  context,
                  InputDecoration(hintText: l10n.reviewWriteShort),
                ),
                textInputAction: TextInputAction.newline,
              ),
              if (!editing)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: share,
                  onChanged: (v) => onShare(v ?? false),
                  title: Text(l10n.feedShareToFeed),
                ),
              FilledButton(
                onPressed: onPost,
                child: Text(editing ? l10n.commonEdit : l10n.feedPublishNow),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
