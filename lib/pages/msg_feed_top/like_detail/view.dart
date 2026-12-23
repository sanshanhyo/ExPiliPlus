import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/pages/msg_feed_top/mobile_notice.dart';
import 'package:ex_piliplus/common/skeleton/msg_feed_top.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/image_type.dart';
import 'package:ex_piliplus/models_new/msg/msg_like_detail/card.dart';
import 'package:ex_piliplus/models_new/msg/msg_like_detail/item.dart';
import 'package:ex_piliplus/pages/msg_feed_top/like_detail/controller.dart';
import 'package:ex_piliplus/utils/app_scheme.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class LikeDetailPage extends StatefulWidget {
  const LikeDetailPage({super.key, this.arguments});

  final Map<String, Object?>? arguments;

  @override
  State<LikeDetailPage> createState() => _LikeDetailPageState();
}

class _LikeDetailPageState extends State<LikeDetailPage> {
  late final LikeDetailController _controller = Get.put(
    LikeDetailController(arguments: widget.arguments),
    tag: Utils.generateRandomString(8),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return NoticeScaffold(
      title: context.l10n.messagesLikeDetails,
      onRefresh: _controller.onRefresh,
      sliver: Obx(() => _buildBody(theme, _controller.loadingState.value)),
    );
  }

  Widget _buildBody(
    ThemeData theme,
    LoadingState<List<MsgLikeDetailItem>?> loadingState,
  ) {
    late final divider = PlatformUtils.isMobile
        ? const SizedBox.shrink()
        : Divider(
            indent: 72,
            endIndent: 20,
            height: 6,
            color: Colors.grey.withValues(alpha: 0.1),
          );
    return switch (loadingState) {
      Loading() => SliverList.builder(
        itemCount: 12,
        itemBuilder: (context, index) => const MsgFeedTopSkeleton(),
      ),
      Success(:final response) => SliverMainAxisGroup(
        slivers: [
          if (_controller.card != null) ...[
            _buildCard(_controller.card!),
            SliverToBoxAdapter(
              child: Divider(
                height: 1,
                color: Colors.grey.withValues(alpha: 0.1),
              ),
            ),
          ],
          SliverList.separated(
            itemCount: response?.length ?? 0,
            itemBuilder: (context, index) {
              if (index == response!.length - 1) {
                _controller.onLoadMore();
              }
              final item = response[index];
              if (PlatformUtils.isMobile) {
                return MobileNotice(
                  name: item.user?.nickname ?? '',
                  avatar: NetworkImgLayer(
                    width: 45,
                    height: 45,
                    type: ImageType.avatar,
                    src: item.user?.avatar,
                  ),
                  action: context.l10n.messagesLikedMyItem(''),
                  date: noticeDate(item.likeTime),
                  previous: index == 0
                      ? null
                      : noticeDate(response[index - 1].likeTime),
                  onTap: item.user?.mid == null
                      ? null
                      : () => Get.toNamed('/member?mid=${item.user!.mid}'),
                );
              }
              return _buildItem(theme, item);
            },
            separatorBuilder: (context, index) => divider,
          ),
        ],
      ),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }

  Widget _buildCard(MsgLikeDetailCard card) {
    if (PlatformUtils.isMobile) {
      return SliverToBoxAdapter(
        child: SafeArea(
          top: false,
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Material(
              color: Theme.of(context).colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                title: Text(
                  [card.business, card.title].whereType<String>().join(' · '),
                ),
                onTap: _controller.uri == null
                    ? null
                    : () => PiliScheme.routePushFromUrl(_controller.uri!),
                trailing: _controller.uri == null
                    ? null
                    : const Icon(Icons.chevron_right_rounded),
              ),
            ),
          ),
        ),
      );
    }
    return SliverToBoxAdapter(
      child: ListTile(
        onTap: () {
          if (_controller.uri != null) {
            PiliScheme.routePushFromUrl(_controller.uri!);
          }
        },
        title: Text('${card.business}: ${card.title}'),
      ),
    );
  }

  Widget _buildItem(ThemeData theme, MsgLikeDetailItem item) {
    return ListTile(
      onTap: () => Get.toNamed('/member?mid=${item.user!.mid}'),
      leading: NetworkImgLayer(
        width: 45,
        height: 45,
        type: ImageType.avatar,
        src: item.user!.avatar,
      ),
      title: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: "${item.user!.nickname}",
              style: theme.textTheme.titleSmall!.copyWith(
                height: 1.5,
                color: theme.colorScheme.primary,
              ),
            ),
            TextSpan(
              text: context.l10n.messagesLikedMyItem(''),
              style: TextStyle(
                fontSize: 13,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        DateFormatUtils.dateFormat(item.likeTime),
        style: theme.textTheme.bodyMedium!.copyWith(
          fontSize: 13,
          color: theme.colorScheme.outline,
        ),
      ),
    );
  }
}
