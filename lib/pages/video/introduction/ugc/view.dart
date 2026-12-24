import 'package:ex_piliplus/pages/video/introduction/ugc/widgets/mobile_intro_sheet.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/assets.dart';
import 'package:ex_piliplus/common/constants.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/animated_height.dart';
import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/common/widgets/expandable.dart';
import 'package:ex_piliplus/common/widgets/gesture/tap_gesture_recognizer.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/pendant_avatar.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart'
    show ReloadScrollPhysics;
import 'package:ex_piliplus/common/widgets/selection_text.dart';
import 'package:ex_piliplus/common/widgets/stat/stat.dart';
import 'package:ex_piliplus/common/widgets/translucent_column.dart';
import 'package:ex_piliplus/models_new/video/video_ai_conclusion/model_result.dart';
import 'package:ex_piliplus/models_new/video/video_detail/data.dart';
import 'package:ex_piliplus/models_new/video/video_detail/desc_v2.dart';
import 'package:ex_piliplus/models_new/video/video_detail/episode.dart';
import 'package:ex_piliplus/models_new/video/video_detail/staff.dart';
import 'package:ex_piliplus/models_new/video/video_detail/stat.dart';
import 'package:ex_piliplus/models_new/video/video_tag/data.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/desktop_author_hover_card.dart';
import 'package:ex_piliplus/pages/mine/controller.dart';
import 'package:ex_piliplus/pages/search/widgets/search_text.dart';
import 'package:ex_piliplus/pages/video/controller.dart';
import 'package:ex_piliplus/pages/video/download_panel/presenter.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/controller.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/widgets/action_item.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/widgets/page.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/widgets/season.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_video_description.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_video_metadata.dart';
import 'package:ex_piliplus/utils/app_scheme.dart';
import 'package:ex_piliplus/utils/bili_colors.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/duration_utils.dart';
import 'package:ex_piliplus/utils/extension/get_ext.dart';
import 'package:ex_piliplus/utils/extension/num_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/localized_server_text.dart';
import 'package:ex_piliplus/utils/extension/string_ext.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/feed_back.dart';
import 'package:ex_piliplus/utils/id_utils.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/request_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

class UgcIntroPanel extends StatefulWidget {
  const UgcIntroPanel({
    super.key,
    required this.heroTag,
    required this.showAiBottomSheet,
    required this.showEpisodes,
    required this.onShowMemberPage,
    required this.isPortrait,
    required this.isHorizontal,
    this.desktop = false,
  });
  final String heroTag;
  final Function showAiBottomSheet;
  final ShowEpisodes showEpisodes;
  final ValueChanged<int?> onShowMemberPage;
  final bool isPortrait;
  final bool isHorizontal;
  final bool desktop;

  @override
  State<UgcIntroPanel> createState() => _UgcIntroPanelState();
}

class _UgcIntroPanelState extends State<UgcIntroPanel> {
  late ColorScheme colorScheme;
  late final UgcIntroController introController;
  late final VideoDetailController videoDetailCtr =
      Get.find<VideoDetailController>(tag: widget.heroTag);
  late final _introActionSettings = GStorage.setting.watch().where(
    (event) =>
        event.key == SettingBoxKey.showIntroDownload ||
        event.key == SettingBoxKey.showIntroWatchLater,
  );

  @override
  void initState() {
    super.initState();
    introController = Get.putOrFind(
      UgcIntroController.new,
      tag: widget.heroTag,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = ColorScheme.of(context);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.desktop) {
      return SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 8),
        sliver: SliverToBoxAdapter(
          child: Obx(() => _desktopDetails(introController.videoDetail.value)),
        ),
      );
    }
    if (_mobile) {
      return SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
        sliver: SliverToBoxAdapter(
          child: Obx(() => _mobileDetails(introController.videoDetail.value)),
        ),
      );
    }
    final isPortrait = widget.isPortrait;
    final isHorizontal = !isPortrait && widget.isHorizontal;
    return SliverPadding(
      padding: const .only(
        left: Style.safeSpace,
        right: Style.safeSpace,
        top: 10,
      ),
      sliver: Obx(
        () {
          final videoDetail = introController.videoDetail.value;
          final isLoading = videoDetail.bvid == null;
          return SliverToBoxAdapter(
            child: GestureDetector(
              onTap: () {
                if (isLoading) return;
                feedBack();
                introController.expand.toggle();
              },
              child: TranslucentColumn(
                crossAxisAlignment: .start,
                children: [
                  NoTranslucentArea(
                    child: _buildOwnerInfo(
                      isLoading,
                      isPortrait,
                      isHorizontal,
                      videoDetail,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildTitle(isLoading, isHorizontal, videoDetail),
                  const SizedBox(height: 8),
                  Stack(
                    clipBehavior: .none,
                    children: [
                      _buildInfo(videoDetail.stat, videoDetail.pubdate),
                      if (introController.enableAi) _aiBtn,
                    ],
                  ),
                  if (introController.showArgueMsg)
                    if (videoDetail.argueInfo?.argueMsg case final argueMsg?
                        when argueMsg.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      _buildArgueInfo(argueMsg),
                    ],
                  if (isHorizontal && PlatformUtils.isDesktop)
                    ..._infos(videoDetail)
                  else
                    Obx(
                      () => AnimatedHeight(
                        expand: introController.expand.value,
                        duration: const Duration(milliseconds: 300),
                        child: TranslucentColumn(
                          mainAxisSize: .min,
                          crossAxisAlignment: .start,
                          children: _infos(videoDetail),
                        ),
                      ),
                    ),
                  _retry(),
                  // 点赞收藏转发 布局样式2
                  if (!isHorizontal) ...[
                    const SizedBox(height: 8),
                    actionGrid(
                      context,
                      isLoading,
                      introController,
                      videoDetail.stat,
                    ),
                  ],
                  // 合集
                  if (!isLoading &&
                      (isPortrait ||
                          !videoDetailCtr
                              .plPlayerController
                              .horizontalSeasonPanel)) ...[
                    if (videoDetail.hasSeason)
                      NoTranslucentArea(
                        child: SeasonPanel(
                          showEpisodes: widget.showEpisodes,
                          ugcIntroController: introController,
                        ),
                      ),
                    if (videoDetail.hasParts)
                      NoTranslucentArea(
                        child: PagePanel(
                          ugcIntroController: introController,
                          bvid: introController.bvid,
                          showEpisodes: widget.showEpisodes,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  bool get _mobile =>
      !widget.desktop && PlatformUtils.isMobile && widget.isPortrait;

  Widget _mobileDetails(VideoDetailData detail) {
    final isLoading = detail.bvid == null;
    final staff = detail.staff;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: isLoading ? null : () => _openDescription(detail),
          onLongPress: isLoading
              ? null
              : () {
                  Feedback.forLongPress(context);
                  Utils.copyText(detail.title ?? '');
                },
          child: Row(
            children: [
              Expanded(child: _buildVideoTitle(detail)),
              if (!isLoading)
                IconButton(
                  onPressed: () => _openDescription(detail),
                  tooltip: context.l10n.videoDescription,
                  icon: const Icon(Icons.keyboard_arrow_down_rounded),
                ),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(child: _buildInfo(detail.stat, detail.pubdate)),
            if (introController.enableAi && !isLoading)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: _buildAiButton(),
              ),
          ],
        ),
        if (introController.showArgueMsg)
          if (detail.argueInfo?.argueMsg case final value?
              when value.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: _buildArgueInfo(value),
            ),
        if (!isLoading && Pref.alwaysExpandIntroPanel)
          ..._descriptionContent(detail),
        const SizedBox(height: 12),
        if (staff != null && staff.isNotEmpty)
          _mobileStaff(staff, detail.owner?.mid)
        else
          _buildOwnerInfo(isLoading, true, false, detail),
        _retry(),
        const SizedBox(height: 10),
        actionGrid(context, isLoading, introController, detail.stat),
        if (!isLoading && detail.hasSeason)
          SeasonPanel(
            mobileGlass: true,
            showEpisodes: widget.showEpisodes,
            ugcIntroController: introController,
          ),
        if (!isLoading && detail.hasParts)
          PagePanel(
            mobileGlass: true,
            ugcIntroController: introController,
            bvid: introController.bvid,
            showEpisodes: widget.showEpisodes,
          ),
      ],
    );
  }

  List<Widget> _descriptionContent(VideoDetailData detail) {
    final rich = detail.descV2;
    final parts = rich != null && rich.isNotEmpty
        ? rich
        : [
            if (detail.desc?.trim().isNotEmpty == true)
              DescV2(type: 1, rawText: detail.desc),
          ];
    return [
      if (parts.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: SelectionText.rich(
            buildDesc(parts),
            style: const TextStyle(fontSize: 15, height: 1.54),
          ),
        ),
      Obx(() {
        final tags = introController.videoTags.value;
        return tags != null && tags.isNotEmpty
            ? _buildTags(tags)
            : const SizedBox.shrink();
      }),
    ];
  }

  void _openDescription(VideoDetailData detail) {
    feedBack();
    final ids = videoDetailCtr.activeVideoIds;
    showMobileIntroSheet(
      context,
      title: context.l10n.videoDescription,
      playerHeight: videoDetailCtr.videoHeight,
      onCopy: () => Utils.copyText(detail.title ?? ''),
      children: [
        _buildVideoTitle(detail, isSelectable: true),
        const SizedBox(height: 10),
        DesktopVideoMetadata(
          statistics: _buildInfo(detail.stat, detail.pubdate),
          bvid: ids.bvid,
          aid: ids.aid,
        ),
        ..._descriptionContent(detail),
      ],
    );
  }

  Widget _mobileStaff(List<Staff> staff, int? ownerMid) {
    final preview = staff.take(3).toList();
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => showMobileIntroSheet(
          context,
          title: context.l10n.videoCooperation,
          playerHeight: videoDetailCtr.videoHeight,
          children: [
            for (final item in staff)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: _buildStaff(true, ownerMid, item),
              ),
          ],
        ),
        child: Row(
          children: [
            SizedBox(
              height: 44,
              width: 40 + 24.0 * (preview.length - 1),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  for (var i = 0; i < preview.length; i++)
                    Positioned(
                      left: i * 24.0,
                      child: CircleAvatar(
                        radius: 20,
                        backgroundColor: colorScheme.surface,
                        child: NetworkImgLayer(
                          type: .avatar,
                          src: preview[i].face,
                          width: 36,
                          height: 36,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    preview.map((e) => e.name).join(' '),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    context.l10n.videoCooperation,
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }

  Widget _retry() => Obx(
    () => introController.status.value
        ? const SizedBox.shrink()
        : Center(
            child: TextButton.icon(
              icon: const Icon(Icons.refresh),
              onPressed: () {
                introController
                  ..status.value = true
                  ..queryVideoIntro();
                if (videoDetailCtr.videoUrl.isNullOrEmpty &&
                    !videoDetailCtr.isQuerying) {
                  videoDetailCtr.queryVideoUrl();
                }
              },
              label: Text(context.l10n.commonTapToReload),
            ),
          ),
  );

  Widget _desktopDetails(VideoDetailData detail) {
    final isLoading = detail.bvid == null;
    final ids = videoDetailCtr.activeVideoIds;
    final descriptionParts = detail.descV2;
    final description = descriptionParts != null && descriptionParts.isNotEmpty
        ? descriptionParts
              .map(
                (item) => item.type == 2
                    ? '@${item.rawText ?? ''}'
                    : item.rawText ?? '',
              )
              .join()
        : detail.desc ?? '';
    final tags = introController.videoTags.value;
    return Column(
      crossAxisAlignment: .start,
      spacing: 8,
      children: [
        _buildVideoTitle(detail, isSelectable: true),
        DesktopVideoMetadata(
          bvid: ids.bvid,
          aid: ids.aid,
          statistics: _buildInfo(detail.stat, detail.pubdate),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final owner = _buildOwnerInfo(isLoading, false, false, detail);
            final actions = actionGrid(
              context,
              isLoading,
              introController,
              detail.stat,
            );
            if (constraints.maxWidth >=
                MediaQuery.textScalerOf(context).scale(710)) {
              return Row(
                spacing: 14,
                children: [
                  Expanded(child: owner),
                  Flexible(flex: 2, child: actions),
                ],
              );
            }
            return Column(
              crossAxisAlignment: .start,
              spacing: 5,
              children: [owner, actions],
            );
          },
        ),
        if (introController.showArgueMsg)
          if (detail.argueInfo?.argueMsg case final argueMsg?
              when argueMsg.isNotEmpty)
            _buildArgueInfo(argueMsg),
        if (description.trim().isNotEmpty)
          DesktopVideoDescription(
            key: ValueKey(detail.bvid),
            text: description,
            richText: descriptionParts == null || descriptionParts.isEmpty
                ? null
                : () => buildDesc(descriptionParts),
          ),
        if (tags != null && tags.isNotEmpty) _buildTags(tags),
        if (!introController.status.value)
          Center(
            child: TextButton.icon(
              icon: const Icon(Icons.refresh),
              onPressed: () {
                introController
                  ..status.value = true
                  ..queryVideoIntro();
                if (videoDetailCtr.videoUrl.isNullOrEmpty &&
                    !videoDetailCtr.isQuerying) {
                  videoDetailCtr.queryVideoUrl();
                }
              },
              label: Text(context.l10n.commonTapToReload),
            ),
          ),
      ],
    );
  }

  Widget _buildArgueInfo(String argueMsg) {
    return Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: .middle,
            child: Padding(
              padding: const .only(right: 2),
              child: Icon(
                size: 13,
                Icons.error_outline,
                color: colorScheme.outline,
              ),
            ),
          ),
          TextSpan(text: context.l10n.localizedVideoNotice(argueMsg)),
        ],
      ),
      style: TextStyle(fontSize: 12, color: colorScheme.outline),
    );
  }

  Widget _buildTitle(
    bool isLoading,
    bool isHorizontal,
    VideoDetailData videoDetail,
  ) {
    if (isLoading) {
      return _buildVideoTitle(videoDetail);
    } else if (isHorizontal && PlatformUtils.isDesktop) {
      return _buildVideoTitle(videoDetail, isSelectable: true);
    }
    return Obx(
      () => ExpandablePanel(
        collapsed: _gestureVideoTitle(videoDetail),
        expanded: _gestureVideoTitle(videoDetail, isExpand: true),
        expand: introController.expand.value,
      ),
    );
  }

  Widget _gestureVideoTitle(
    VideoDetailData videoDetail, {
    bool isExpand = false,
  }) {
    return GestureDetector(
      onLongPress: () {
        Feedback.forLongPress(context);
        Utils.copyText(videoDetail.title ?? '');
      },
      child: _buildVideoTitle(videoDetail, isExpand: isExpand),
    );
  }

  List<Widget> _infos(VideoDetailData videoDetail) => [
    const SizedBox(height: 8, width: .infinity),
    Row(
      spacing: 12,
      mainAxisSize: .min,
      children: [
        GestureDetector(
          onTap: () => Utils.copyText(introController.bvid),
          child: Text(
            introController.bvid,
            style: TextStyle(fontSize: 14, color: colorScheme.secondary),
          ),
        ),
        GestureDetector(
          onTap: () => Utils.copyText('av${introController.aid}'),
          child: Text(
            'av${introController.aid}',
            style: TextStyle(fontSize: 14, color: colorScheme.secondary),
          ),
        ),
      ],
    ),
    if (videoDetail.descV2 case final descV2? when descV2.isNotEmpty) ...[
      const SizedBox(height: 8),
      SelectionText.rich(
        buildDesc(descV2),
        style: const TextStyle(height: 1.4),
      ),
    ],
    NoTranslucentArea(
      child: Obx(() {
        final videoTags = introController.videoTags.value;
        if (videoTags == null || videoTags.isEmpty) {
          return const SizedBox.shrink();
        }
        return _buildTags(videoTags);
      }),
    ),
  ];

  WidgetSpan _labelWidget(String text, Color bgColor, Color textColor) {
    return WidgetSpan(
      alignment: .middle,
      child: Container(
        padding: const .symmetric(horizontal: 4, vertical: 3),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: const BorderRadius.all(Radius.circular(4)),
        ),
        child: Text(
          text,
          textScaler: TextScaler.noScaling,
          strutStyle: const StrutStyle(
            leading: 0,
            height: 1,
            fontSize: 12,
          ),
          style: TextStyle(
            height: 1,
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
        ),
      ),
    );
  }

  Widget _buildVideoTitle(
    VideoDetailData videoDetail, {
    bool isExpand = false,
    bool isSelectable = false,
  }) {
    Widget child() {
      final videoLabel = videoDetailCtr.videoLabel.value;
      final textSpan = TextSpan(
        children: [
          if (videoLabel.isNotEmpty) ...[
            WidgetSpan(
              alignment: .middle,
              child: Container(
                padding: const .symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer,
                  borderRadius: const BorderRadius.all(Radius.circular(4)),
                ),
                child: Row(
                  mainAxisSize: .min,
                  children: [
                    Stack(
                      clipBehavior: .none,
                      alignment: Alignment.center,
                      children: [
                        Icon(
                          Icons.shield_outlined,
                          size: 16,
                          color: colorScheme.onSecondaryContainer,
                        ),
                        Icon(
                          Icons.play_arrow_rounded,
                          size: 12,
                          color: colorScheme.onSecondaryContainer,
                        ),
                      ],
                    ),
                    Text(
                      videoLabel,
                      textScaler: TextScaler.noScaling,
                      strutStyle: const StrutStyle(
                        leading: 0,
                        height: 1,
                        fontSize: 13,
                      ),
                      style: TextStyle(
                        height: 1,
                        fontSize: 13,
                        color: colorScheme.onSecondaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const TextSpan(text: ' '),
          ],
          if (videoDetail.isUpowerExclusive == true) ...[
            _labelWidget(
              context.l10n.videoSupporterOnly,
              colorScheme.isDark
                  ? colorScheme.error
                  : colorScheme.errorContainer,
              colorScheme.isDark
                  ? colorScheme.onError
                  : colorScheme.onErrorContainer,
            ),
            const TextSpan(text: ' '),
          ] else if (videoDetail.rights?.isSteinGate == 1) ...[
            _labelWidget(
              context.l10n.videoInteractive,
              colorScheme.secondaryContainer,
              colorScheme.onSecondaryContainer,
            ),
            const TextSpan(text: ' '),
          ],
          TextSpan(text: videoDetail.title ?? ''),
        ],
      );
      if (isSelectable) {
        return SelectionText.rich(
          textSpan,
          style: widget.desktop || _mobile
              ? Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700)
              : const TextStyle(fontSize: 16),
        );
      }
      return Text.rich(
        textSpan,
        maxLines: isExpand ? null : 2,
        overflow: isExpand ? null : .ellipsis,
        style: _mobile
            ? const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                height: 1.32,
              )
            : const TextStyle(fontSize: 16),
      );
    }

    if (videoDetailCtr.plPlayerController.enableSponsorBlock) {
      return Obx(child);
    }
    return child();
  }

  Widget followButton(BuildContext context) {
    return Obx(
      () {
        int attr = introController.followStatus.value.attribute ?? 0;
        return TextButton(
          onPressed: () => introController.actionRelationMod(context),
          style: _mobile
              ? TextButton.styleFrom(
                  shape: const StadiumBorder(),
                  minimumSize: const Size(72, 40),
                  foregroundColor: attr == 0
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                  backgroundColor: attr == 0
                      ? colorScheme.primary.withValues(alpha: .13)
                      : colorScheme.onSurface.withValues(alpha: .06),
                  side: BorderSide(
                    color: attr == 0
                        ? colorScheme.primary.withValues(alpha: .22)
                        : colorScheme.outlineVariant,
                    width: .7,
                  ),
                )
              : TextButton.styleFrom(
                  tapTargetSize: .shrinkWrap,
                  visualDensity: const VisualDensity(vertical: -2.8),
                  foregroundColor: attr != 0
                      ? colorScheme.outline
                      : colorScheme.onSecondaryContainer,
                  backgroundColor: attr != 0
                      ? colorScheme.onInverseSurface
                      : colorScheme.secondaryContainer,
                ),
          child: Text(
            switch (attr) {
              1 => context.l10n.memberQuietlyFollowing,
              2 => context.l10n.memberFollowing,
              4 || 6 => context.l10n.memberMutualFollow,
              128 => context.l10n.memberBlocked,
              -10 => context.l10n.memberSpecialFollow,
              _ => context.l10n.memberFollow,
            },
            style: const TextStyle(fontSize: 13),
          ),
        );
      },
    );
  }

  Widget actionGrid(
    BuildContext context,
    bool isLoading,
    UgcIntroController introController,
    VideoStat? stat,
  ) {
    final desktop = widget.desktop;
    final mobile = _mobile;
    return StreamBuilder(
      stream: _introActionSettings,
      builder: (context, snapshot) {
        final actions = <Widget>[
          Obx(
            () => ActionItem(
              mobile: mobile,
              horizontal: desktop,
              animation: introController.tripleAnimation,
              icon: const Icon(FontAwesomeIcons.thumbsUp),
              selectIcon: const Icon(FontAwesomeIcons.solidThumbsUp),
              selectStatus: introController.hasLike.value,
              semanticsLabel: context.l10n.commonLike,
              text: !isLoading && stat != null
                  ? NumUtils.numFormat(stat.like)
                  : null,
              onStartTriple: introController.onStartTriple,
              onCancelTriple: introController.onCancelTriple,
            ),
          ),
          Obx(
            () => ActionItem(
              mobile: mobile,
              horizontal: desktop,
              icon: const Icon(FontAwesomeIcons.thumbsDown),
              selectIcon: const Icon(FontAwesomeIcons.solidThumbsDown),
              onTap: () => introController.handleAction(
                introController.actionDislikeVideo,
              ),
              selectStatus: introController.hasDislike.value,
              semanticsLabel: context.l10n.commonDislike,
              text: desktop ? null : context.l10n.commonDislike,
            ),
          ),
          Obx(
            () => ActionItem(
              mobile: mobile,
              horizontal: desktop,
              animation: introController.tripleAnimation,
              icon: const Icon(FontAwesomeIcons.b),
              selectIcon: const Icon(FontAwesomeIcons.b),
              onTap: introController.actionCoinVideo,
              selectStatus: introController.hasCoin,
              semanticsLabel: context.l10n.videoCoin,
              text: !isLoading && stat != null
                  ? NumUtils.numFormat(stat.coin)
                  : null,
            ),
          ),
          Obx(
            () => ActionItem(
              mobile: mobile,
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
              text: !isLoading && stat != null
                  ? NumUtils.numFormat(stat.favorite)
                  : null,
            ),
          ),
          if (!desktop && Pref.showIntroDownload)
            ActionItem(
              mobile: mobile,
              icon: const Icon(CustomIcons.download),
              onTap: () => videoDetailCtr.onDownload(context),
              text: context.l10n.videoDownload,
              semanticsLabel: context.l10n.videoDownload,
            ),
          if (!desktop && Pref.showIntroWatchLater)
            Obx(
              () => ActionItem(
                mobile: mobile,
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
            mobile: mobile,
            horizontal: desktop,
            icon: const Icon(FontAwesomeIcons.shareFromSquare),
            onTap: () => introController.actionShareVideo(context),
            selectStatus: false,
            semanticsLabel: context.l10n.commonShare,
            text: !isLoading && stat?.share != null
                ? NumUtils.numFormat(stat!.share!)
                : null,
          ),
          if (desktop) _desktopMoreActions(context, isLoading),
        ];
        if (mobile) return MobileVideoActions(actions: actions);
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

  Widget _desktopMoreActions(BuildContext context, bool isLoading) {
    final l10n = context.l10n;
    return glassPopupButton<VoidCallback>(
      tooltip: l10n.commonSeeMore,
      enabled: !isLoading,
      icon: const Icon(Icons.more_horiz_rounded, size: 20),
      padding: EdgeInsets.zero,
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
      onSelected: (action) => action(),
      itemBuilder: (context) => [
        if (Pref.showIntroDownload)
          PopupMenuItem(
            value: () => videoDetailCtr.onDownload(this.context),
            child: Text(l10n.videoDownload),
          ),
        if (Pref.showIntroWatchLater)
          PopupMenuItem(
            value: () =>
                introController.handleAction(introController.viewLater),
            child: Text(l10n.mineWatchLater),
          ),
        PopupMenuItem(
          value: () => Utils.copyText(introController.bvid),
          child: Text('${l10n.commonCopy} BV'),
        ),
        PopupMenuItem(
          value: () => Utils.copyText('av${introController.aid}'),
          child: Text('${l10n.commonCopy} AV'),
        ),
      ],
    );
  }

  static final RegExp urlRegExp = RegExp(
    Constants.urlRegex.pattern + r'|av\d+|bv[a-z\d]{10}|(?:\d+[:：])?\d+[:：]\d+',
    caseSensitive: false,
  );

  TextSpan buildDesc(List<DescV2> descV2) {
    // type
    // 1 普通文本
    // 2 @用户
    final List<TextSpan> spanChildren = descV2.map((currentDesc) {
      switch (currentDesc.type) {
        case 1:
          final List<InlineSpan> spanChildren = <InlineSpan>[];
          currentDesc.rawText?.splitMapJoin(
            urlRegExp,
            onMatch: (Match match) {
              final matchStr = match[0]!;
              final matchStrLowerCase = matchStr.toLowerCase();
              if (matchStrLowerCase.startsWith('http')) {
                spanChildren.add(
                  TextSpan(
                    text: matchStr,
                    style: TextStyle(color: colorScheme.primary),
                    recognizer: NoDeadlineTapGestureRecognizer()
                      ..onTap = () {
                        PageUtils.handleWebview(matchStr);
                      },
                  ),
                );
              } else if (matchStrLowerCase.startsWith('av')) {
                try {
                  int aid = int.parse(matchStr.substring(2));
                  IdUtils.av2bv(aid);
                  spanChildren.add(
                    TextSpan(
                      text: matchStr,
                      style: TextStyle(color: colorScheme.primary),
                      recognizer: NoDeadlineTapGestureRecognizer()
                        ..onTap = () => PiliScheme.videoPush(aid, null),
                    ),
                  );
                } catch (e) {
                  spanChildren.add(TextSpan(text: matchStr));
                }
              } else if (matchStrLowerCase.startsWith('bv')) {
                try {
                  IdUtils.bv2av(matchStr);
                  spanChildren.add(
                    TextSpan(
                      text: matchStr,
                      style: TextStyle(color: colorScheme.primary),
                      recognizer: NoDeadlineTapGestureRecognizer()
                        ..onTap = () => PiliScheme.videoPush(null, matchStr),
                    ),
                  );
                } catch (e) {
                  spanChildren.add(TextSpan(text: matchStr));
                }
              } else {
                spanChildren.add(
                  TextSpan(
                    text: matchStr,
                    style: TextStyle(color: colorScheme.primary),
                    recognizer: NoDeadlineTapGestureRecognizer()
                      ..onTap = () {
                        try {
                          Get.find<VideoDetailController>(
                            tag: widget.heroTag,
                          ).plPlayerController.seekToFromUser(
                            Duration(
                              seconds: DurationUtils.parseDuration(matchStr),
                            ),
                          );
                        } catch (_) {}
                      },
                  ),
                );
              }
              return '';
            },
            onNonMatch: (String nonMatchStr) {
              spanChildren.add(TextSpan(text: nonMatchStr));
              return '';
            },
          );
          return TextSpan(children: spanChildren);
        case 2:
          final Color colorSchemePrimary = colorScheme.primary;
          return TextSpan(
            text: '@${currentDesc.rawText}',
            style: TextStyle(color: colorSchemePrimary),
            recognizer: NoDeadlineTapGestureRecognizer()
              ..onTap = () => Get.toNamed('/member?mid=${currentDesc.bizId}'),
          );
        default:
          return const TextSpan();
      }
    }).toList();
    return TextSpan(children: spanChildren);
  }

  Widget _buildOwnerInfo(
    bool isLoading,
    bool isPortrait,
    bool isHorizontal,
    VideoDetailData videoDetail,
  ) {
    final mid = videoDetail.owner?.mid;
    return Row(
      children: [
        if (videoDetail.staff case final staff? when staff.isNotEmpty)
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: .horizontal,
              hitTestBehavior: .deferToChild,
              physics: ReloadScrollPhysics(controller: introController),
              child: Row(
                spacing: 25,
                children: staff
                    .map((e) => _buildStaff(isPortrait, mid, e))
                    .toList(),
              ),
            ),
          )
        else ...[
          Expanded(
            child: Align(
              alignment: .centerLeft,
              child: _buildAvatar(
                () {
                  if (mid != null) {
                    feedBack();
                    if (widget.desktop ||
                        (!isPortrait && introController.horizontalMemberPage)) {
                      widget.onShowMemberPage(mid);
                    } else {
                      Get.toNamed(
                        '/member?mid=$mid&from_view_aid=${videoDetailCtr.aid}',
                      );
                    }
                  }
                },
              ),
            ),
          ),
          if (!_mobile || !isLoading) followButton(context),
        ],
        if (isHorizontal) ...[
          const SizedBox(width: 10),
          Expanded(
            child: actionGrid(
              context,
              isLoading,
              introController,
              videoDetail.stat,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStaff(
    bool isPortrait,
    int? ownerMid,
    Staff item,
  ) {
    void onTap() => Get.toNamed(
      '/member?mid=${item.mid}&from_view_aid=${videoDetailCtr.aid}',
    );
    final mid = int.tryParse('${item.mid}');
    final child = GestureDetector(
      behavior: .opaque,
      onTap: () {
        if (widget.desktop && mid != null && mid > 0) {
          widget.onShowMemberPage(mid);
        } else if (item.mid == ownerMid &&
            !isPortrait &&
            introController.horizontalMemberPage) {
          widget.onShowMemberPage(ownerMid);
        } else {
          onTap();
        }
      },
      onSecondaryTap:
          widget.desktop ||
              (PlatformUtils.isDesktop && introController.horizontalMemberPage)
          ? onTap
          : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: .none,
            children: [
              NetworkImgLayer(
                type: .avatar,
                src: item.face,
                width: 35,
                height: 35,
                fadeInDuration: Duration.zero,
                fadeOutDuration: Duration.zero,
              ),
              if (item.official?.type case final type? when type != -1)
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: .circle,
                      color: colorScheme.surface,
                    ),
                    child: item.official?.type == 0
                        ? const Icon(
                            Icons.offline_bolt,
                            color: BiliColors.yellow,
                            size: 14,
                          )
                        : const Icon(
                            Icons.offline_bolt,
                            color: Colors.lightBlueAccent,
                            size: 14,
                          ),
                  ),
                ),
              Positioned(
                top: 0,
                right: -6,
                child: Obx(
                  () {
                    if (introController.staffRelations['status'] == true &&
                        introController.staffRelations['${item.mid}'] == null) {
                      return Material(
                        type: .transparency,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => RequestUtils.actionRelationMod(
                            context: context,
                            mid: item.mid,
                            isFollow: false,
                            afterMod: (val) =>
                                introController.staffRelations['${item.mid}'] =
                                    true,
                          ),
                          child: Ink(
                            padding: const .all(2),
                            decoration: BoxDecoration(
                              color: colorScheme.secondaryContainer,
                              shape: .circle,
                            ),
                            child: Icon(
                              MdiIcons.plus,
                              size: 16,
                              color: colorScheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
          Flexible(
            fit: FlexFit.loose,
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .start,
              children: [
                Text(
                  item.name ?? '',
                  maxLines: 1,
                  overflow: .ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: (item.vip?.status ?? 0) > 0 && item.vip?.type == 2
                        ? colorScheme.vipColor
                        : null,
                  ),
                ),
                Text(
                  item.title ?? '',
                  style: TextStyle(fontSize: 12, color: colorScheme.outline),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return widget.desktop && mid != null && mid > 0
        ? DesktopAuthorHoverCard(
            mid: mid,
            name: item.name ?? '',
            face: item.face,
            child: child,
          )
        : child;
  }

  Widget _buildAvatar(VoidCallback onPushMember) => Obx(() {
    final userStat = introController.userStat.value;
    final card = userStat.card;
    final isVip = (card?.vip?.status ?? 0) > 0;
    final owner = widget.desktop || _mobile
        ? introController.videoDetail.value.owner
        : null;
    final name = card?.name ?? owner?.name ?? '';
    final face = card?.face ?? owner?.face;
    final labels = Column(
      crossAxisAlignment: .start,
      mainAxisSize: .min,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: .ellipsis,
          style: TextStyle(
            fontSize: _mobile ? 15 : 13,
            fontWeight: _mobile ? FontWeight.w600 : null,
            color: isVip && card?.vip?.type == 2 ? colorScheme.vipColor : null,
          ),
        ),
        if ((!widget.desktop && !_mobile) || card != null)
          Text(
            context.l10n.memberFollowersAndVideos(
              NumUtils.numFormat(userStat.follower),
              NumUtils.numFormat(userStat.archiveCount),
            ),
            maxLines: widget.desktop || _mobile ? 1 : null,
            overflow: widget.desktop || _mobile ? TextOverflow.ellipsis : null,
            style: TextStyle(fontSize: 12, color: colorScheme.outline),
          ),
      ],
    );
    final avatar = GestureDetector(
      onTap: onPushMember,
      behavior: .opaque,
      onSecondaryTap:
          widget.desktop ||
              (PlatformUtils.isDesktop && introController.horizontalMemberPage)
          ? () => Get.toNamed(
              '/member?mid=${owner?.mid ?? card?.mid}&from_view_aid=${videoDetailCtr.aid}',
            )
          : null,
      child: Row(
        spacing: 10,
        mainAxisSize: .min,
        children: [
          PendantAvatar(
            face,
            size: _mobile ? 40 : 35,
            badgeSize: 14,
            vipStatus: card?.vip?.status,
            officialType: card?.official?.type,
          ),
          if (widget.desktop || _mobile) Flexible(child: labels) else labels,
        ],
      ),
    );
    final mid = owner?.mid;
    return widget.desktop && mid != null && mid > 0
        ? DesktopAuthorHoverCard(
            mid: mid,
            name: name,
            face: face,
            child: avatar,
          )
        : avatar;
  });

  Widget _buildInfo(VideoStat? stat, int? pubdate) {
    final children = <Widget>[
      StatWidget(
        type: .play,
        value: stat?.view,
        color: colorScheme.outline,
      ),
      StatWidget(
        type: .danmaku,
        value: stat?.danmaku,
        color: colorScheme.outline,
      ),
      Text(
        DateFormatUtils.format(pubdate),
        style: TextStyle(
          fontSize: 12,
          color: colorScheme.outline,
        ),
      ),
      if (MineController.anonymity.value)
        Icon(
          MdiIcons.incognito,
          size: 15,
          color: colorScheme.outline,
          semanticLabel: context.l10n.mineEnterIncognito,
        ),
      if (introController.isShowOnlineTotal)
        Obx(
          () => Text(
            context.l10n.playerWatchingNow(introController.total.value),
            style: TextStyle(fontSize: 12, color: colorScheme.outline),
          ),
        ),
      if (widget.desktop && introController.enableAi) _buildAiButton(),
    ];
    return widget.desktop || _mobile
        ? Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: children,
          )
        : Row(spacing: 10, children: children);
  }

  Widget get _aiBtn => Positioned(
    right: 8,
    child: Center(child: _buildAiButton()),
  );

  Widget _buildAiButton() => Tooltip(
    message: context.l10n.videoAiSummary,
    child: GestureDetector(
      behavior: .opaque,
      onTap: () async {
        final l10n = context.l10n;
        if (introController.aiConclusionResult == null) {
          await introController.aiConclusion();
        }
        if (introController.aiConclusionResult case AiConclusionResult(
          :final summary,
          :final outline,
        )) {
          if (summary?.isNotEmpty == true || outline?.isNotEmpty == true) {
            widget.showAiBottomSheet();
          } else {
            SmartDialog.showToast(
              l10n.videoAiSummaryNotSupported,
            );
          }
        }
      },
      child: Image.asset(
        semanticLabel: context.l10n.videoAiSummary,
        Assets.ai,
        height: 18,
        width: 18,
        cacheHeight: 18.cacheSize(context),
      ),
    ),
  );

  Widget _buildTags(List<VideoTagItem> tags) {
    return Padding(
      padding: const .only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: tags
            .map(
              (item) => SearchText(
                fontSize: widget.desktop ? 11 : 13,
                padding: widget.desktop
                    ? const EdgeInsets.symmetric(horizontal: 8, vertical: 3)
                    : const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                text: switch (item.tagType) {
                  'bgm' => context.l10n.videoBgmPrefix(
                    item.tagName!.replaceFirst('发现', ''),
                  ),
                  'topic' => '#${item.tagName}',
                  _ => item.tagName!,
                },
                onTap: switch (item.tagType) {
                  'bgm' => (_) => Get.toNamed(
                    '/musicDetail',
                    parameters: {'musicId': item.musicId!},
                  ),
                  'topic' => (_) => Get.toNamed(
                    '/dynTopic',
                    parameters: {'id': item.tagId!.toString()},
                  ),
                  _ => (tagName) => Get.toNamed(
                    '/searchResult',
                    parameters: {'keyword': tagName},
                  ),
                },
                onLongPress: Utils.copyText,
              ),
            )
            .toList(),
      ),
    );
  }
}
