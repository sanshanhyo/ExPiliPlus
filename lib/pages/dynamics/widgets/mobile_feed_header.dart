import 'package:ex_piliplus/http/loading_state.dart' show Loading;

import 'dart:ui' as ui;

import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/models/common/dynamic/dynamics_type.dart';
import 'package:ex_piliplus/models/dynamics/up.dart';
import 'package:ex_piliplus/pages/dynamics/controller.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/feed_picker.dart';
import 'package:ex_piliplus/pages/dynamics_create/view.dart';
import 'package:ex_piliplus/pages/home/view.dart' show userAvatar;
import 'package:ex_piliplus/pages/live_follow/view.dart';
import 'package:ex_piliplus/pages/main/controller.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

enum _Action { create, authors, live, mine, layout, profile, avatarSize }

/// One fixed toolbar. The horizontal list never competes with the
/// vertical feed for scroll offsets or inherits its primary controller.
class MobileFeedHeader extends StatelessWidget {
  const MobileFeedHeader({
    super.key,
    required this.owner,
    required this.main,
    this.large = false,
  });
  final bool large;
  static double heightFor(bool large) => large ? 76 : 54;
  static double extentFor(bool large) => large ? 70 : 47;
  final DynamicsController owner;
  final MainController main;

  static final _blur = ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12);

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final effects = VisualEffects.of(context);
    final l = context.l10n;
    return SafeArea(
      bottom: false,
      child: ClipRect(
        child: BackdropFilter(
          enabled: effects.blur,
          filter: _blur,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  colors.surface.withValues(alpha: effects.opacity(.95)),
                  colors.surface.withValues(alpha: effects.opacity(.75)),
                ],
              ),
              border: Border(
                bottom: BorderSide(
                  color: colors.outlineVariant.withValues(alpha: .31),
                  width: .5,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: [
                  SizedBox.square(
                    dimension: 44,
                    child: Center(
                      child: userAvatar(
                        theme: Theme.of(context),
                        mainController: main,
                        l10n: l,
                        onPressed: main.toMinePage,
                      ),
                    ),
                  ),
                  ListenableBuilder(
                    listenable: owner.tabController,
                    builder: (_, _) => owner.tabController.index == 0
                        ? const SizedBox.shrink()
                        : IconButton(
                            tooltip: l.feedAllUpdates,
                            icon: const Icon(Icons.close_rounded, size: 19),
                            onPressed: () {
                              owner.onSelectUp(-1);
                              owner.loadingState.refresh();
                            },
                          ),
                  ),
                  Expanded(child: _AuthorStrip(owner, large)),
                  MobileFeedActions(owner: owner, showSize: true),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MobileFeedActions extends StatelessWidget {
  const MobileFeedActions({
    super.key,
    required this.owner,
    this.showSize = false,
  });
  final bool showSize;
  final DynamicsController owner;
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: l.commonSearch,
          icon: const Icon(Icons.search_rounded, size: 22),
          onPressed: () => showFeedPicker(context, owner, authors: false),
        ),
        glassPopupButton<_Action>(
          tooltip: l.feedMoreActions,
          icon: const Icon(Icons.more_horiz_rounded),
          onSelected: (value) {
            switch (value) {
              case _Action.avatarSize:
                GStorage.setting.put(
                  SettingBoxKey.largeFeedAvatars,
                  !owner.largeAvatars.value,
                );
              case _Action.profile:
                Get.toNamed('/member?mid=${owner.currentMid}');
              case _Action.create:
                CreateDynPanel.onCreateDyn(context);
              case _Action.authors:
                showFeedPicker(context, owner, authors: true);
              case _Action.live:
                Get.to(const LiveFollowPage());
              case _Action.mine:
                owner.onSelectUp(Accounts.main.mid);
                owner.loadingState.refresh();
              case _Action.layout:
                GStorage.setting.put(
                  SettingBoxKey.dynamicsWaterfallFlow,
                  !owner.waterfall.value,
                );
            }
          },
          itemBuilder: (_) {
            final waterfall = owner.waterfall.value;
            final zh = Localizations.localeOf(context).languageCode == 'zh';
            return [
              for (final (value, icon, title) in [
                if (showSize)
                  (
                    _Action.avatarSize,
                    Icons.account_circle_outlined,
                    owner.largeAvatars.value
                        ? (zh
                              ? (Localizations.localeOf(context).scriptCode ==
                                        'Hant'
                                    ? '切換為小頭像'
                                    : '切换为小头像')
                              : 'Small avatars')
                        : (zh
                              ? (Localizations.localeOf(context).scriptCode ==
                                        'Hant'
                                    ? '切換為大頭像'
                                    : '切换为大头像')
                              : 'Large avatars'),
                  ),
                (_Action.create, Icons.edit_square, l.feedCreatePost),
                if (owner.tabController.index == DynamicsTabType.up.index &&
                    owner.currentMid > 0)
                  (
                    _Action.profile,
                    Icons.account_circle_outlined,
                    zh ? '进入个人空间' : 'View profile',
                  ),
                (
                  _Action.authors,
                  Icons.people_outline_rounded,
                  l.followAll,
                ),
                (
                  _Action.live,
                  Icons.sensors_rounded,
                  l.navigationLive,
                ),
                (
                  _Action.mine,
                  Icons.person_outline_rounded,
                  l.feedMe,
                ),
                (
                  _Action.layout,
                  waterfall
                      ? Icons.view_agenda_outlined
                      : Icons.grid_view_rounded,
                  waterfall
                      ? (zh ? '切换为单列' : 'Single column')
                      : (zh ? '切换为瀑布流' : 'Waterfall'),
                ),
              ])
                PopupMenuItem(
                  value: value,
                  child: Row(
                    children: [
                      Icon(icon, size: 19),
                      const SizedBox(width: 12),
                      Flexible(child: Text(title)),
                    ],
                  ),
                ),
            ];
          },
        ),
      ],
    );
  }
}

List<UpItem> feedHeaderAuthors(
  FollowUpModel data, {
  required bool includeLive,
}) {
  final seen = <int>{};
  return [
    if (includeLive)
      for (final item in data.liveUsers?.items ?? const <LiveUserItem>[])
        if (seen.add(item.mid)) item,
    for (final item in data.upList ?? const <UpItem>[])
      if (seen.add(item.mid)) item,
  ];
}

class _AuthorStrip extends StatelessWidget {
  const _AuthorStrip(this.owner, this.large);
  final bool large;
  final DynamicsController owner;
  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final l = context.l10n;
    return Obx(() {
      final state = owner.loadingState.value;
      final data = state.dataOrNull;
      if (data == null) {
        return Center(
          child: state is Loading
              ? const GlassMotion.dots()
              : IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: owner.onReload,
                ),
        );
      }
      final authors = feedHeaderAuthors(
        data,
        includeLive: owner.showLiveUp || data.upList?.isNotEmpty != true,
      );
      final live = {
        for (final item in data.liveUsers?.items ?? const <LiveUserItem>[])
          item.mid,
      };
      if (authors.isEmpty) {
        return TextButton(
          onPressed: () => showFeedPicker(context, owner, authors: true),
          child: Text(
            l.followAll,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        );
      }
      return NotificationListener<ScrollEndNotification>(
        onNotification: (event) {
          if (event.metrics.extentAfter < 200 && owner.hasMoreAuthors) {
            owner.onLoadMore();
          }
          return false;
        },
        child: ListenableBuilder(
          listenable: owner.tabController,
          builder: (context, _) {
            final showSelection =
                owner.tabController.index == DynamicsTabType.up.index;
            return ListView.builder(
              primary: false,
              controller: owner.scrollController,
              scrollDirection: Axis.horizontal,
              itemExtent: MobileFeedHeader.extentFor(large),
              itemCount: authors.length + 1,
              itemBuilder: (context, i) {
                if (i == authors.length) {
                  return IconButton(
                    tooltip: l.followAll,
                    icon: const Icon(Icons.people_outline_rounded),
                    onPressed: () =>
                        showFeedPicker(context, owner, authors: true),
                  );
                }
                final author = authors[i];
                final selected =
                    showSelection && owner.currentMid == author.mid;
                final streaming = live.contains(author.mid);
                final effects = VisualEffects.of(context);
                final accent = streaming
                    ? const Color(0xffed5474)
                    : colors.primary;
                return Semantics(
                  button: true,
                  selected: selected,
                  label: [author.uname, if (streaming) l.liveNow].join(' '),
                  child: InkWell(
                    customBorder: large
                        ? const StadiumBorder()
                        : const CircleBorder(),

                    onLongPress: () => Get.toNamed('/member?mid=${author.mid}'),
                    onTap: () {
                      author.hasUpdate = false;
                      owner.onSelectUp(selected ? -1 : author.mid);
                      owner.loadingState.refresh();
                    },
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              AnimatedContainer(
                                duration: effects.duration(170),
                                curve: Curves.easeOutCubic,
                                width: large ? 45 : 40,
                                height: large ? 45 : 40,
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    width: selected ? 2 : 1.4,
                                    color: selected
                                        ? colors.primary
                                        : streaming || author.hasUpdate == true
                                        ? accent
                                        : Colors.transparent,
                                  ),
                                ),
                                child: NetworkImgLayer(
                                  width: large ? 38 : 34,
                                  height: large ? 38 : 34,
                                  type: .avatar,
                                  src: author.face,
                                ),
                              ),
                              if (streaming || selected)
                                Positioned(
                                  bottom: -1,
                                  right: -1,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: selected ? colors.primary : accent,
                                      border: Border.all(
                                        color: colors.surface,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Icon(
                                      selected
                                          ? Icons.check_rounded
                                          : Icons.graphic_eq_rounded,
                                      size: 13,
                                      color: selected
                                          ? colors.onPrimary
                                          : Colors.white,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (large)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                              child: ExcludeSemantics(
                                child: Text(
                                  author.uname ?? '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textScaler: MediaQuery.textScalerOf(context)
                                      .clamp(maxScaleFactor: 1.55),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.1,
                                    color: selected
                                        ? colors.primary
                                        : colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      );
    });
  }
}
