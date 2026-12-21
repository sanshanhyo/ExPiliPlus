import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/http/member.dart';
import 'package:ex_piliplus/pages/video/member/desktop_uploads.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/common/skeleton/video_card_h.dart';
import 'package:ex_piliplus/common/sliver_single_child_delegate.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart'
    show displacement;
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/common/widgets/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart'
    show platformAlwaysClampingPhysics;
import 'package:ex_piliplus/common/widgets/sliver/sliver_pinned_header.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/image_preview_type.dart';
import 'package:ex_piliplus/models/common/image_type.dart';
import 'package:ex_piliplus/models/common/member/user_info_type.dart';
import 'package:ex_piliplus/models/member/info.dart';
import 'package:ex_piliplus/models_new/space/space_archive/item.dart';
import 'package:ex_piliplus/models_new/video/video_detail/episode.dart';
import 'package:ex_piliplus/pages/fan/view.dart';
import 'package:ex_piliplus/pages/follow/view.dart';
import 'package:ex_piliplus/pages/member_video/widgets/video_card_h_member_video.dart';
import 'package:ex_piliplus/pages/video/controller.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/controller.dart';
import 'package:ex_piliplus/pages/video/member/controller.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/bili_utils.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/request_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class HorizontalMemberPage extends StatefulWidget {
  const HorizontalMemberPage({
    super.key,
    required this.mid,
    required this.videoDetailController,
    required this.ugcIntroController,
    this.desktop = false,
  }) : onExpand = null;

  const HorizontalMemberPage.profile({
    super.key,
    required this.mid,
    required this.onExpand,
  }) : desktop = true,
       videoDetailController = null,
       ugcIntroController = null;

  final VoidCallback? onExpand;
  final dynamic mid;
  final bool desktop;
  final VideoDetailController? videoDetailController;
  final UgcIntroController? ugcIntroController;

  @override
  State<HorizontalMemberPage> createState() => _HorizontalMemberPageState();
}

class _HorizontalMemberPageState extends State<HorizontalMemberPage> {
  late final HorizontalMemberPageController _controller;
  late final account = Accounts.main;
  late final String _bvid;
  late ColorScheme colorScheme;
  late final _isRefreshing = RxBool(false);

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      HorizontalMemberPageController(
        mid: widget.mid,
        loadArchive: !widget.desktop,
        currAid: widget.videoDetailController?.aid.toString(),
      ),
      tag: widget.desktop
          ? Utils.makeHeroTag(widget.mid)
          : widget.videoDetailController!.heroTag,
    );
    _bvid = widget.videoDetailController?.bvid ?? '';
    if (widget.desktop) return;
    if (_controller.loadingState.value
        case Success<List<SpaceArchiveItem>?> res) {
      final index = res.response?.indexWhere((e) => e.bvid == _bvid) ?? -1;
      if (index != -1) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _controller.scrollController.jumpTo(112.0 * index);
        });
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = ColorScheme.of(context);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.desktop) return _desktopPanel();
    return Material(
      child: Obx(
        () => _buildUserPage(_controller.userState.value),
      ),
    );
  }

  Widget _desktopPanel() {
    final panel = DesktopSidePanelScope.maybeOf(context);
    Widget closeButton() =>
        panel?.leading(context) ??
        IconButton(
          tooltip: context.l10n.commonClose,
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).maybePop(),
        );
    final details = widget.ugcIntroController?.videoDetail.value;
    final owner = details?.owner;
    final staff = details?.staff
        ?.where((s) => '${s.mid}' == '${widget.mid}')
        .firstOrNull;
    final name = staff?.name ?? owner?.name;
    return Material(
      child: Column(
        children: [
          Obx(() {
            final info = _controller.userState.value.dataOrNull;
            if (info != null) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildUserInfo(info)),
                  closeButton(),
                ],
              );
            }
            // A failed profile request must not hide the independent upload list.
            return ListTile(
              title: DesktopExpandableTitle(
                onExpand: _openProfile,
                child: Text(
                  name ?? context.l10n.memberTabUploads,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              subtitle: Text(context.l10n.memberViewProfile),
              onTap: _openProfile,
              trailing: closeButton(),
            );
          }),
          const Divider(height: 1),
          Expanded(
            child: DesktopUploaderArchive(
              aid: _controller.currAid,
              bvid: widget.videoDetailController?.bvid,
              load: (order, {aid, newer = false, inclusive = false}) =>
                  MemberHttp.spaceArchive(
                    type: .video,
                    mid: widget.mid,
                    aid: aid,
                    order: order,
                    sort: newer ? .asc : null,
                    includeCursor: inclusive ? true : null,
                  ),
              buildRow: (item, current) => VideoCardHMemberVideo(
                videoItem: item,
                bvid: _bvid,
                desktopPanel: true,
                onTap: panel == null || widget.ugcIntroController == null
                    ? null
                    : () {
                        if (item.bvid == null) return;
                        if (item.bvid == _bvid) {
                          panel.close();
                          return;
                        }
                        final intro = widget.ugcIntroController!;
                        panel.close(() {
                          if (!intro.isClosed) {
                            intro.onChangeEpisode(
                              BaseEpisodeItem(
                                bvid: item.bvid,
                                cid: item.cid,
                                cover: item.cover,
                              ),
                            );
                          }
                        });
                      },
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openProfile() {
    if (widget.onExpand case final expand?) return expand();
    void open() => Get.toNamed('/member?mid=${widget.mid}&fullscreen=1');
    final panel = DesktopSidePanelScope.maybeOf(context);
    if (panel == null) {
      open();
    } else {
      panel.close(open);
    }
  }

  Future<void> _loadPrevAndKeepPos() async {
    assert(_controller.hasPrev);
    _isRefreshing.value = true;
    final lastCount = _controller.loadingState.value.dataOrNull?.length;
    await _controller.onRefresh();
    if (mounted) {
      _isRefreshing.value = false;
      final newCount = _controller.loadingState.value.dataOrNull?.length;
      if (lastCount != null && newCount != null && newCount > lastCount) {
        _controller.scrollController.jumpTo((newCount - lastCount) * 112);
      }
    }
  }

  bool onNotification(ScrollEndNotification notification) {
    if (notification.metrics.pixels == 0 &&
        _controller.hasPrev &&
        !_controller.isLoading) {
      _loadPrevAndKeepPos();
    }
    return false;
  }

  Widget _buildUserPage(LoadingState userState) {
    return switch (userState) {
      Loading() => m3eLoading,
      Success(:final response) => Column(
        children: [
          _buildUserInfo(response),
          Expanded(
            child: Stack(
              clipBehavior: .none,
              children: [
                NotificationListener<ScrollEndNotification>(
                  onNotification: onNotification,
                  child: CustomScrollView(
                    physics: platformAlwaysClampingPhysics,
                    controller: _controller.scrollController,
                    slivers: [
                      SliverPadding(
                        padding: EdgeInsets.only(
                          bottom:
                              MediaQuery.viewPaddingOf(context).bottom + 100,
                        ),
                        sliver: Obx(
                          () => _buildVideoList(_controller.loadingState.value),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: displacement + 35,
                  child: RefreshIndicator_(isRefreshing: _isRefreshing),
                ),
              ],
            ),
          ),
        ],
      ),
      Error(:final errMsg) => scrollErrorWidget(
        controller: _controller.scrollController,
        errMsg: errMsg,
        onReload: () {
          _controller.userState.value = LoadingState<MemberInfoModel>.loading();
          _controller.getUserInfo();
        },
      ),
    };
  }

  Widget _buildHeader() {
    return SliverPinnedHeader(
      backgroundColor: colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            ?_buildCount(),
            _buildSortBtn(),
          ],
        ),
      ),
    );
  }

  Widget? _buildCount() {
    final count = _controller.count;
    if (count != null) {
      return Text(
        context.l10n.videoCount(count),
        style: const TextStyle(fontSize: 13),
      );
    }
    return null;
  }

  Widget _buildSortBtn() {
    return TextButton.icon(
      style: Style.buttonStyle,
      onPressed: () => _controller
        ..lastAid = widget.videoDetailController?.aid.toString()
        ..queryBySort(),
      icon: Icon(
        Icons.sort,
        size: 16,
        color: colorScheme.secondary,
      ),
      label: Text(
        _controller.order.label,
        style: TextStyle(
          fontSize: 13,
          color: colorScheme.secondary,
        ),
      ),
    );
  }

  Widget _buildVideoList(
    LoadingState<List<SpaceArchiveItem>?> loadingState,
  ) {
    return switch (loadingState) {
      Loading() => const SliverFixedExtentList(
        delegate: SliverSingleChildDelegate(
          count: 10,
          child: VideoCardHSkeleton(),
        ),
        itemExtent: 112,
      ),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverMainAxisGroup(
                slivers: [
                  _buildHeader(),
                  SliverFixedExtentList.builder(
                    itemBuilder: (context, index) {
                      if (index == response.length - 1 && _controller.hasNext) {
                        _controller.onLoadMore();
                      }
                      final videoItem = response[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: VideoCardHMemberVideo(
                          videoItem: videoItem,
                          bvid: _bvid,
                          onTap: () {
                            Get.back();
                            widget.ugcIntroController!.onChangeEpisode(
                              BaseEpisodeItem(
                                bvid: videoItem.bvid,
                                cid: videoItem.cid,
                                cover: videoItem.cover,
                              ),
                            );
                          },
                        ),
                      );
                    },
                    itemCount: response.length,
                    itemExtent: 112,
                  ),
                ],
              )
            : HttpError(onReload: _controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }

  Widget _buildUserInfo(MemberInfoModel memberInfoModel) {
    return Padding(
      padding: const .only(left: 16, top: 10, right: 16, bottom: 3),
      child: Row(
        spacing: 10,
        children: [
          if (memberInfoModel.face != null &&
              (!widget.desktop || MediaQuery.widthOf(context) >= 460))
            _buildAvatar(memberInfoModel.face!),
          Expanded(child: _buildInfo(memberInfoModel)),
        ],
      ),
    );
  }

  Column _buildInfo(MemberInfoModel memberInfoModel) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Flexible(
            child: DesktopExpandableTitle(
              onExpand: widget.desktop ? _openProfile : null,
              child: GestureDetector(
                onTap: () => Utils.copyText(memberInfoModel.name ?? ''),
                child: Text(
                  memberInfoModel.name ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color:
                        (memberInfoModel.vip?.status ?? -1) > 0 &&
                            memberInfoModel.vip?.type == 2
                        ? colorScheme.vipColor
                        : null,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (memberInfoModel.level case final level?)
            BiliUtils.levelPicture(
              level,
              isSeniorMember: memberInfoModel.isSeniorMember == 1,
              height: 11,
            ),
        ],
      ),
      const SizedBox(height: 4),
      Obx(
        () => FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: UserInfoType.values
                .map(
                  (e) => _buildChildInfo(
                    type: e,
                    userStat: _controller.userStat,
                    memberInfoModel: memberInfoModel,
                  ),
                )
                .expand((child) sync* {
                  yield SizedBox(
                    height: 10,
                    width: 20,
                    child: VerticalDivider(
                      width: 1,
                      color: colorScheme.outline,
                    ),
                  );
                  yield child;
                })
                .skip(1)
                .toList(),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Row(
        spacing: 8,
        children: [
          Expanded(
            child: FilledButton.tonal(
              style: FilledButton.styleFrom(
                backgroundColor: memberInfoModel.isFollowed == true
                    ? colorScheme.onInverseSurface
                    : null,
                foregroundColor: memberInfoModel.isFollowed == true
                    ? colorScheme.outline
                    : null,
                padding: EdgeInsets.zero,
                tapTargetSize: .shrinkWrap,
                visualDensity: const VisualDensity(vertical: -2),
              ),
              onPressed: () {
                if (widget.mid == account.mid) {
                  Get.toNamed('/editProfile');
                } else {
                  if (!account.isLogin) {
                    SmartDialog.showToast(context.l10n.accountPleaseSignIn);
                    return;
                  }
                  RequestUtils.actionRelationMod(
                    context: context,
                    mid: widget.mid,
                    isFollow: memberInfoModel.isFollowed ?? false,
                    afterMod: (attribute) {
                      if (_controller.isClosed) return;
                      final intro = widget.ugcIntroController;
                      if (widget.desktop &&
                          intro != null &&
                          !intro.isClosed &&
                          intro.videoDetail.value.owner?.mid == widget.mid) {
                        intro.followStatus
                          ..value.attribute = attribute
                          ..refresh();
                      }
                      _controller
                        ..userState.value.data.isFollowed = attribute != 0
                        ..userState.refresh();
                    },
                  );
                }
              },
              child: Text(
                widget.mid == account.mid
                    ? context.l10n.memberEditProfile
                    : memberInfoModel.isFollowed == true
                    ? context.l10n.memberFollowing
                    : context.l10n.memberFollow,
                maxLines: 1,
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ),
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.zero,
                tapTargetSize: .shrinkWrap,
                visualDensity: const VisualDensity(vertical: -2),
              ),
              onPressed: _openProfile,
              child: Text(
                context.l10n.memberViewProfile,
                maxLines: 1,
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    ],
  );

  Widget _buildChildInfo({
    required UserInfoType type,
    required Map userStat,
    required MemberInfoModel memberInfoModel,
  }) {
    dynamic num;
    final panel = DesktopSidePanelScope.maybeOf(context);
    VoidCallback? onTap;
    switch (type) {
      case UserInfoType.fan:
        num = userStat['follower'] != null
            ? NumUtils.numFormat(userStat['follower'])
            : '';
        onTap = () => FansPage.toFansPage(
          mid: widget.mid,
          name: memberInfoModel.name,
        );
        if (panel != null) {
          onTap = () => panel.push<void>(
            (_) => FansPage(mid: widget.mid),
            name: '/video/uploader/fans',
          );
        }
      case UserInfoType.follow:
        num = userStat['following'] ?? '';
        onTap = () => FollowPage.toFollowPage(
          mid: widget.mid,
          name: memberInfoModel.name,
        );
        if (panel != null) {
          onTap = () => panel.push<void>(
            (_) => FollowPage(mid: widget.mid),
            name: '/video/uploader/follow',
          );
        }
      case UserInfoType.like:
        num = userStat['likes'] != null
            ? NumUtils.numFormat(userStat['likes'])
            : '';
    }
    return GestureDetector(
      onTap: onTap,
      child: Text(
        '$num${type.localizedTitle(context.l10n)}',
        style: TextStyle(
          fontSize: 14,
          color: colorScheme.outline,
        ),
      ),
    );
  }

  Widget _buildAvatar(String face) => GestureDetector(
    onTap: () => PageUtils.imageView(
      imgList: [SourceModel(url: face)],
    ),
    child: NetworkImgLayer(
      src: face,
      type: ImageType.avatar,
      width: 70,
      height: 70,
    ),
  );
}
