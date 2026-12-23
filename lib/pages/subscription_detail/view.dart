import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/sub/sub/list.dart';
import 'package:ex_piliplus/models_new/sub/sub_detail/data.dart';
import 'package:ex_piliplus/models_new/sub/sub_detail/media.dart';
import 'package:ex_piliplus/pages/common/page_order/page_order_btn_mixin.dart';
import 'package:ex_piliplus/pages/subscription_detail/controller.dart';
import 'package:ex_piliplus/pages/subscription_detail/widget/sub_video_card.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class SubDetailPage extends StatefulWidget {
  const SubDetailPage({super.key, this.initialItem, this.heroTag});

  final SubItemModel? initialItem;
  final String? heroTag;

  @override
  State<SubDetailPage> createState() => _SubDetailPageState();

  static Future<void>? toSubDetailPage(
    int id, {
    String? heroTag,
    SubItemModel? subInfo,
  }) {
    return Get.toNamed(
      '/subDetail',
      arguments: {
        'id': id,
        'subInfo': subInfo,
        'heroTag': heroTag,
      },
    );
  }
}

class _SubDetailPageState extends State<SubDetailPage>
    with
        GridMixin,
        LibraryLayoutMixin<SubDetailPage>,
        PageOrderBtnMixin<SubDetailPage, SubDetailData, SubDetailItemModel> {
  @override
  late final SubDetailController controller;

  @override
  void initState() {
    super.initState();
    controller = Get.put(
      SubDetailController(
        initialItem: widget.initialItem,
        initialHeroTag: widget.heroTag,
      ),
      tag: Utils.makeHeroTag(widget.initialItem?.id ?? Get.parameters['id']),
    );
  }

  @override
  String get libraryKey => 'subDetail';
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final padding = MediaQuery.viewPaddingOf(context);
    final panel = DesktopSidePanelScope.maybeOf(context);
    final mobile = PlatformUtils.isMobile && panel == null;
    if (mobile) {
      return Scaffold(
        appBar: LibraryAppBar(
          title: Obx(() {
            final info = controller.loadingState.value.isSuccess
                ? controller.subInfo
                : widget.initialItem;
            return Text(
              info?.title ?? context.l10n.mineSubscriptions,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            );
          }),
          actions: [pageOrderBtn, libraryLayoutButton()],
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: refreshIndicator(
            onRefresh: controller.onRefresh,
            child: CustomScrollView(
              controller: controller.scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Obx(() {
                    final info = controller.loadingState.value.isSuccess
                        ? controller.subInfo
                        : widget.initialItem;
                    return info == null
                        ? const SizedBox.shrink()
                        : _mobileIntro(context, info);
                  }),
                ),
                SliverPadding(
                  padding: EdgeInsets.only(bottom: padding.bottom + 14),
                  sliver: Obx(
                    () => _buildBody(controller.loadingState.value, panel),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Material(
      color: theme.colorScheme.surface,
      child: refreshIndicator(
        onRefresh: controller.onRefresh,
        child: CustomScrollView(
          controller: controller.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            _appBar(theme, padding, panel),
            SliverPadding(
              padding: EdgeInsets.only(
                top: 7,
                left: padding.left,
                right: padding.right,
                bottom: padding.bottom + (panel == null ? 100 : 12),
              ),
              sliver: Obx(
                () => _buildBody(controller.loadingState.value, panel),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    LoadingState<List<SubDetailItemModel>?> loadingState,
    DesktopSidePanelScope? panel,
  ) {
    return switch (loadingState) {
      Loading() =>
        panel == null
            ? gridSkeleton
            : gridSkeletonWith(DesktopSidePanelScope.listGridDelegate),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? PlatformUtils.isMobile && panel == null
                  ? LibrarySliver(
                      layout: libraryLayout,
                      itemCount: response.length,
                      itemBuilder: (context, index) {
                        if (index == response.length - 1) {
                          controller.onLoadMore();
                        }
                        return SubVideoCardH(
                          videoItem: response[index],
                          layout: libraryLayout,
                        );
                      },
                    )
                  : SliverGrid.builder(
                      gridDelegate: panel == null
                          ? gridDelegate
                          : DesktopSidePanelScope.listGridDelegate,
                      itemBuilder: (context, index) {
                        if (index == response.length - 1) {
                          controller.onLoadMore();
                        }
                        return SubVideoCardH(
                          videoItem: response[index],
                        );
                      },
                      itemCount: response.length,
                    )
            : HttpError(onReload: controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

  Widget _mobileIntro(BuildContext context, SubItemModel info) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 18),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [scheme.primary.withValues(alpha: .08), scheme.surface],
        ),
      ),
      child: LibraryItem(
        layout: LibraryLayout.list,
        cover: LayoutBuilder(
          builder: (_, box) {
            final image = NetworkImgLayer(
              src: info.cover,
              width: box.maxWidth,
              height: box.maxHeight,
            );
            return controller.heroTag == null
                ? image
                : Hero(tag: controller.heroTag!, child: image);
          },
        ),
        title: Text(info.title ?? ''),
        subtitle: info.upper == null
            ? null
            : InkWell(
                onTap: info.upper?.mid == null
                    ? null
                    : () => Get.toNamed('/member?mid=${info.upper!.mid}'),
                child: Text(
                  info.upper!.name ?? '',
                  style: TextStyle(color: scheme.primary),
                ),
              ),
        detail: Text(
          '${context.l10n.subscriptionTotalVideos(NumUtils.numFormat(info.mediaCount))} · ${context.l10n.subscriptionPlayCount(NumUtils.numFormat(info.viewCount ?? info.cntInfo?.play))}',
        ),
      ),
    );
  }

  Widget _appBar(
    ThemeData theme,
    EdgeInsets padding,
    DesktopSidePanelScope? panel,
  ) {
    final info = controller.subInfo;
    if (info != null) return _buildAppBar(theme, padding, info, panel);
    return Obx(() {
      final info = controller.loadingState.value.isSuccess
          ? controller.subInfo
          : null;
      return info == null
          ? SliverAppBar(leading: panel?.leading(context))
          : _buildAppBar(theme, padding, info, panel);
    });
  }

  Widget _buildAppBar(
    ThemeData theme,
    EdgeInsets padding,
    SubItemModel info,
    DesktopSidePanelScope? panel,
  ) {
    final style = TextStyle(
      height: 1,
      fontSize: 12.5,
      color: theme.colorScheme.outline,
    );
    Widget cover = NetworkImgLayer(
      width: 176,
      height: 110,
      src: info.cover,
    );
    if (controller.heroTag != null) {
      cover = Hero(
        tag: controller.heroTag!,
        child: cover,
      );
    }
    return SliverAppBar.medium(
      leading: panel?.leading(context),
      expandedHeight: kToolbarHeight + 132,
      pinned: true,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            info.title ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium,
          ),
          Text(
            context.l10n.subscriptionTotalVideos(
              NumUtils.numFormat(info.mediaCount),
            ),
            style: theme.textTheme.labelMedium,
          ),
        ],
      ),
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: theme.dividerColor.withValues(alpha: 0.2),
              ),
            ),
          ),
          padding: EdgeInsets.only(
            top: kToolbarHeight + padding.top + 10,
            left: 12 + padding.left,
            right: 12,
            bottom: 12,
          ),
          child: Row(
            spacing: 12,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cover,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        info.title ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (info.upper case final upper?)
                      GestureDetector(
                        onTap: () => Get.toNamed('/member?mid=${upper.mid}'),
                        child: Text(
                          upper.name ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: theme.colorScheme.primary),
                        ),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      context.l10n.subscriptionTotalVideos(
                        NumUtils.numFormat(info.mediaCount),
                      ),
                      style: style,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      context.l10n.subscriptionPlayCount(
                        NumUtils.numFormat(
                          info.viewCount ?? info.cntInfo?.play,
                        ),
                      ),
                      style: style,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [pageOrderBtn, const SizedBox(width: 10)],
    );
  }
}
