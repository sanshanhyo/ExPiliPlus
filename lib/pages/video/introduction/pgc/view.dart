import 'dart:math';

import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/badge.dart';
import 'package:ex_piliplus/common/widgets/button/icon_button.dart';
import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/image_viewer/hero.dart';
import 'package:ex_piliplus/common/widgets/selection_text.dart';
import 'package:ex_piliplus/common/widgets/stat/stat.dart';
import 'package:ex_piliplus/models/common/image_preview_type.dart';
import 'package:ex_piliplus/models/common/image_type.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/result.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/stat.dart';
import 'package:ex_piliplus/models_new/video/video_detail/episode.dart';
import 'package:ex_piliplus/models_new/video/video_tag/data.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/desktop_author_hover_card.dart';
import 'package:ex_piliplus/pages/search/widgets/search_text.dart';
import 'package:ex_piliplus/pages/video/controller.dart';
import 'package:ex_piliplus/pages/video/download_panel/presenter.dart';
import 'package:ex_piliplus/pages/video/introduction/pgc/controller.dart';
import 'package:ex_piliplus/pages/video/introduction/pgc/widgets/episode.dart';
import 'package:ex_piliplus/pages/video/introduction/pgc/widgets/season.dart';
import 'package:ex_piliplus/pages/video/introduction/pgc/widgets/section.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/widgets/action_item.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_video_description.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_video_metadata.dart';
import 'package:ex_piliplus/utils/extension/get_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';

class PgcIntroPage extends StatefulWidget {
  final String heroTag;
  final ShowEpisodes showEpisodes;
  final Function(PgcInfoModel videoDetail, List<VideoTagItem>? videoTags)
  showIntroDetail;
  final double maxWidth;
  final bool isPortrait;
  final bool desktop;

  const PgcIntroPage({
    super.key,
    required this.heroTag,
    required this.showEpisodes,
    required this.showIntroDetail,
    required this.maxWidth,
    required this.isPortrait,
    this.desktop = false,
  });

  @override
  State<PgcIntroPage> createState() => _PgcIntroPageState();
}

class _PgcIntroPageState extends State<PgcIntroPage> {
  late final PgcIntroController introController;
  late final VideoDetailController videoDetailCtr;
  late ColorScheme colorScheme;
  late final _introActionSettings = GStorage.setting.watch().where(
    (event) =>
        event.key == SettingBoxKey.showIntroDownload ||
        event.key == SettingBoxKey.showIntroWatchLater,
  );

  @override
  void initState() {
    super.initState();
    introController = Get.putOrFind(
      PgcIntroController.new,
      tag: widget.heroTag,
    );
    videoDetailCtr = introController.videoDetailCtr;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = ColorScheme.of(context);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.desktop) {
      return Obx(() {
        final cid = videoDetailCtr.cid.value;
        final item = introController.pgcItem;
        final title =
            introController.videoDetail.value.title ?? item.title ?? '';
        final brief = introController.isPgc ? null : _buildBrief(item);
        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 8),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(child: _desktopDetails(item, title, cid)),
              ?brief,
            ],
          ),
        );
      });
    }
    final item = introController.pgcItem;
    final isPortrait = widget.isPortrait;
    Widget sliver = SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              _buildCover(item),
              Expanded(child: _buildInfoPanel(isPortrait, item)),
            ],
          ),
          const SizedBox(height: 6),
          // 点赞收藏转发 布局样式2
          if (introController.isPgc) actionGrid(item.stat!, introController),
          if (isPortrait ||
              !videoDetailCtr.plPlayerController.horizontalSeasonPanel) ...[
            // seasons
            if (item.hasSeasons)
              Padding(
                padding: const .only(top: 5),
                child: SeasonPanel(
                  pgcController: introController,
                  onSeasonChanged: () {
                    if (mounted) setState(() {});
                  },
                ),
              ),
            // 番剧分集
            if (item.hasEpisodes)
              EpisodePanel(
                pgcController: introController,
                showEpisodes: widget.showEpisodes,
                onChangeEpisode: introController.onChangeEpisode,
              ),
          ],
          if (item.hasSections)
            SectionPanel(
              pgcController: introController,
              showEpisodes: widget.showEpisodes,
              onChangeEpisode: introController.onChangeEpisode,
            ),
        ],
      ),
    );
    if (!introController.isPgc) {
      final brief = _buildBrief(item);
      if (brief != null) {
        sliver = SliverMainAxisGroup(slivers: [sliver, brief]);
      }
    }
    return SliverPadding(
      padding: const .fromLTRB(
        Style.safeSpace,
        Style.safeSpace,
        Style.safeSpace,
        Style.safeSpace + 50,
      ),
      sliver: sliver,
    );
  }

  Widget _desktopDetails(PgcInfoModel item, String title, int cid) {
    final l10n = context.l10n;
    final ids = videoDetailCtr.activeVideoIds;
    final description = (item.evaluate ?? item.subtitle)?.trim() ?? '';
    final tags = introController.videoTags.value;
    final stat = item.stat;
    final subtitle = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: colorScheme.outline);
    return Column(
      crossAxisAlignment: .start,
      spacing: 8,
      children: [
        SelectionText(
          title,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        DesktopVideoMetadata(
          bvid: ids.bvid,
          aid: ids.aid,
          statistics: Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (stat != null) StatWidget(type: .play, value: stat.view),
              if (stat != null) StatWidget(type: .danmaku, value: stat.danmaku),
              if (item.newEp?.desc case final update? when update.isNotEmpty)
                Text(update, style: subtitle),
              if (item.publish?.pubTimeShow case final date?
                  when date.isNotEmpty)
                Text(date, style: subtitle),
            ],
          ),
        ),
        if (!introController.isPgc) _buildPugvOwners(item),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (introController.isPgc) _subscribeButton(),
            if (introController.isPgc && stat != null)
              actionGrid(stat, introController),
            TextButton.icon(
              onPressed: () => widget.showIntroDetail(item, tags),
              icon: const Icon(Icons.info_outline_rounded, size: 16),
              label: Text(l10n.videoDescription),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            ),
          ],
        ),
        if (description.isNotEmpty)
          DesktopVideoDescription(key: ValueKey(cid), text: description),
        if (tags != null && tags.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final tag in tags)
                if (tag.tagName case final name? when name.isNotEmpty)
                  SearchText(
                    text: name,
                    fontSize: 11,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    onTap: (keyword) => Get.toNamed(
                      '/searchResult',
                      parameters: {'keyword': keyword},
                    ),
                  ),
            ],
          ),
      ],
    );
  }

  Widget? _buildBrief(PgcInfoModel item) {
    final img = item.brief?.img;
    if (img != null && img.isNotEmpty) {
      final maxWidth = widget.maxWidth - 24;
      double padding = max(0, maxWidth - 400);
      final imgWidth = maxWidth - padding;
      padding = padding / 2;
      return SliverPadding(
        padding: .only(top: 10, left: padding, right: padding),
        sliver: SliverMainAxisGroup(
          slivers: img.map((e) {
            return SliverToBoxAdapter(
              child: NetworkImgLayer(
                type: .emote,
                src: e.url,
                width: imgWidth,
                height: imgWidth * e.aspectRatio,
              ),
            );
          }).toList(),
        ),
      );
    }
    return null;
  }

  Widget _buildCover(PgcInfoModel item) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: () => PageUtils.imageView(
            imgList: [SourceModel(url: item.cover!)],
          ),
          child: fromHero(
            tag: item.cover!,
            child: NetworkImgLayer(
              width: 115,
              height: 153,
              src: item.cover!,
            ),
          ),
        ),
        if (item.rating != null)
          PBadge(
            text: context.l10n.videoRating(item.rating!.score!.toString()),
            top: null,
            right: 6,
            bottom: 6,
            left: null,
          ),
        if (!introController.isPgc)
          Positioned(
            right: 6,
            bottom: 6,
            child: Obx(() {
              final isFav = introController.isFav.value;
              return iconButton(
                size: 28,
                iconSize: 26,
                tooltip: isFav
                    ? context.l10n.commonRemoveFromFavorites
                    : context.l10n.commonAddToFavorites,
                onPressed: () => introController.onFavPugv(isFav),
                icon: isFav
                    ? const Icon(Icons.star_rounded)
                    : const Icon(Icons.star_border_rounded),
                bgColor: isFav
                    ? colorScheme.secondaryContainer
                    : colorScheme.onInverseSurface,
                iconColor: isFav
                    ? colorScheme.onSecondaryContainer
                    : colorScheme.onSurfaceVariant,
              );
            }),
          ),
      ],
    );
  }

  Widget _buildInfoPanel(bool isPortrait, PgcInfoModel item) {
    if (introController.isPgc) {
      Widget title() => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 20,
        children: [
          Expanded(
            child: Text(
              item.title!,
              style: const TextStyle(fontSize: 16),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          _subscribeButton(),
        ],
      );
      List<Widget> desc() => [
        Text(
          item.newEp!.desc!,
          style: TextStyle(fontSize: 12, color: colorScheme.outline),
        ),
        Text.rich(
          TextSpan(
            children: [
              if (item.areas?.isNotEmpty == true)
                TextSpan(text: '${item.areas!.first.name!}  '),
              TextSpan(
                text: item.publish!.pubTimeShow!,
              ),
            ],
          ),
          style: TextStyle(fontSize: 12, color: colorScheme.outline),
        ),
      ];
      Widget stat() => Wrap(
        spacing: 6,
        runSpacing: 2,
        children: [
          StatWidget(type: .play, value: item.stat!.view),
          StatWidget(type: .danmaku, value: item.stat!.danmaku),
          if (!isPortrait) ...desc(),
        ],
      );
      return GestureDetector(
        onTap: () => widget.showIntroDetail(
          item,
          introController.videoTags.value,
        ),
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          height: 153,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title(),
              stat(),
              const SizedBox(height: 5),
              if (isPortrait) ...desc(),
              const SizedBox(height: 5),
              Expanded(
                child: Text(
                  context.l10n.videoDescriptionWithContent(item.evaluate ?? ''),
                  style: TextStyle(fontSize: 13, color: colorScheme.outline),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildPugvOwners(item),
        Text(
          item.title!,
          style: const TextStyle(fontSize: 16),
        ),
        if (item.subtitle?.isNotEmpty == true) ...[
          const SizedBox(height: 5),
          Text(
            item.subtitle!,
            style: TextStyle(
              fontSize: 13,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget _subscribeButton() => Obx(() {
    final isFollowed = introController.isFollowed.value;
    final followStatus = introController.followStatus.value;
    final l10n = context.l10n;
    final type = introController.localizedPgcType(l10n);
    return FilledButton.tonal(
      style: FilledButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        visualDensity: VisualDensity.compact,
        foregroundColor: isFollowed ? colorScheme.outline : null,
        backgroundColor: isFollowed ? colorScheme.onInverseSurface : null,
      ),
      onPressed: followStatus == -1
          ? null
          : () {
              if (isFollowed) {
                showPgcFollowDialog(
                  context: context,
                  type: type,
                  followStatus: followStatus,
                  onUpdateStatus: (status) {
                    if (status == -1) {
                      introController.pgcDel();
                    } else {
                      introController.pgcUpdate(status);
                    }
                  },
                );
              } else {
                introController.pgcAdd();
              }
            },
      child: Text(isFollowed ? l10n.videoAlreadyFollowing(type) : type),
    );
  });

  Widget _buildPugvOwners(PgcInfoModel item) {
    Widget upInfo(int mid, String avatar, String name, {String? role}) {
      final child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Get.toNamed('/member?mid=$mid'),
        child: Row(
          spacing: 8,
          mainAxisSize: MainAxisSize.min,
          children: [
            NetworkImgLayer(
              src: avatar,
              width: 35,
              height: 35,
              type: ImageType.avatar,
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name),
                if (role != null && role.isNotEmpty)
                  Text(
                    role,
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.outline,
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
      return widget.desktop && mid > 0
          ? DesktopAuthorHoverCard(
              mid: mid,
              name: name,
              face: avatar,
              child: child,
            )
          : child;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (item.cooperators?.isNotEmpty == true) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 25,
              children: item.cooperators!.map((e) {
                return upInfo(e.mid!, e.avatar!, e.nickName!, role: e.role);
              }).toList(),
            ),
          ),
          if (!widget.desktop) const SizedBox(height: 6),
        ] else if (item.upInfo?.mid != null) ...[
          upInfo(
            item.upInfo!.mid!,
            item.upInfo!.avatar!,
            item.upInfo!.uname!,
          ),
          if (!widget.desktop) const SizedBox(height: 6),
        ],
      ],
    );
  }

  Widget actionGrid(PgcStat stat, PgcIntroController introController) {
    final desktop = widget.desktop;
    return StreamBuilder(
      stream: _introActionSettings,
      builder: (context, snapshot) {
        final actions = <Widget>[
          Obx(
            () => ActionItem(
              horizontal: desktop,
              animation: introController.tripleAnimation,
              icon: const Icon(FontAwesomeIcons.thumbsUp),
              selectIcon: const Icon(FontAwesomeIcons.solidThumbsUp),
              selectStatus: introController.hasLike.value,
              semanticsLabel: context.l10n.commonLike,
              text: NumUtils.numFormat(stat.like),
              onStartTriple: introController.onStartTriple,
              onCancelTriple: introController.onCancelTriple,
            ),
          ),
          Obx(
            () => ActionItem(
              horizontal: desktop,
              animation: introController.tripleAnimation,
              icon: const Icon(FontAwesomeIcons.b),
              selectIcon: const Icon(FontAwesomeIcons.b),
              onTap: introController.actionCoinVideo,
              selectStatus: introController.hasCoin,
              semanticsLabel: context.l10n.videoCoin,
              text: NumUtils.numFormat(stat.coin),
            ),
          ),
          Obx(
            () => ActionItem(
              horizontal: desktop,
              animation: introController.tripleAnimation,
              icon: const Icon(FontAwesomeIcons.star),
              selectIcon: const Icon(FontAwesomeIcons.solidStar),
              onTap: () => introController.showFavBottomSheet(context),
              onLongPress: () => introController.showFavBottomSheet(
                context,
                isLongPress: true,
              ),
              selectStatus: introController.hasFav.value,
              semanticsLabel: context.l10n.commonAddToFavorites,
              text: NumUtils.numFormat(stat.favorite),
            ),
          ),
          if (Pref.showIntroDownload)
            ActionItem(
              horizontal: desktop,
              icon: const Icon(CustomIcons.download),
              onTap: () => videoDetailCtr.onDownload(context),
              text: context.l10n.videoDownload,
              semanticsLabel: context.l10n.videoDownload,
            ),
          if (Pref.showIntroWatchLater)
            Obx(
              () => ActionItem(
                horizontal: desktop,
                icon: const Icon(FontAwesomeIcons.clock),
                selectIcon: const Icon(FontAwesomeIcons.solidClock),
                onTap: () =>
                    introController.handleAction(introController.viewLater),
                selectStatus: introController.hasLater.value,
                semanticsLabel: context.l10n.mineWatchLater,
                text: context.l10n.mineWatchLater,
              ),
            ),
          ActionItem(
            horizontal: desktop,
            icon: const Icon(FontAwesomeIcons.shareFromSquare),
            onTap: () => introController.actionShareVideo(context),
            selectStatus: false,
            semanticsLabel: context.l10n.commonRepost,
            text: NumUtils.numFormat(stat.share),
          ),
        ];
        return desktop
            ? Wrap(
                spacing: 4,
                runSpacing: 3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: actions,
              )
            : SizedBox(
                height: 48,
                child: Row(crossAxisAlignment: .start, children: actions),
              );
      },
    );
  }
}
