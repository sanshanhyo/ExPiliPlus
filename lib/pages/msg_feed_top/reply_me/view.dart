import 'package:ex_piliplus/pages/msg_feed_top/mobile_notice.dart';
import 'package:ex_piliplus/common/skeleton/msg_feed_top.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/flutter/list_tile.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/grpc/bilibili/app/im/v1.pbenum.dart'
    show IMSettingType;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/image_type.dart';
import 'package:ex_piliplus/models_new/msg/msg_reply/item.dart';
import 'package:ex_piliplus/pages/msg_feed_top/reply_me/controller.dart';
import 'package:ex_piliplus/pages/whisper_settings/view.dart';
import 'package:ex_piliplus/utils/app_scheme.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart' hide ListTile;
import 'package:get/get.dart';

class ReplyMePage extends StatefulWidget {
  const ReplyMePage({super.key});

  @override
  State<ReplyMePage> createState() => _ReplyMePageState();
}

class _ReplyMePageState extends State<ReplyMePage> {
  final _replyMeController = Get.put(ReplyMeController());

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return NoticeScaffold(
      title: context.l10n.messagesRepliesToMe,
      onRefresh: _replyMeController.onRefresh,
      settings: () => Get.to(
        const WhisperSettingsPage(
          imSettingType: IMSettingType.SETTING_TYPE_OLD_REPLY_ME,
        ),
      ),
      sliver: Obx(
        () => _buildBody(theme, _replyMeController.loadingState.value),
      ),
    );
  }

  Widget _buildBody(
    ThemeData theme,
    LoadingState<List<MsgReplyItem>?> loadingState,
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
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverList.separated(
                itemCount: response.length,
                itemBuilder: (context, int index) {
                  if (index == response.length - 1) {
                    _replyMeController.onLoadMore();
                  }

                  MsgReplyItem item = response[index];

                  void onLongPress() => showConfirmDialog(
                    actionType: ConfirmAction.delete,
                    context: context,
                    title: Text(
                      context.l10n.messagesDeleteNotificationConfirm,
                    ),
                    onConfirm: () =>
                        _replyMeController.onRemove(item.id, index),
                  );

                  void onTap() {
                    String? nativeUri = item.item?.nativeUri;
                    if (nativeUri == null ||
                        nativeUri.isEmpty ||
                        nativeUri.startsWith('?')) {
                      return;
                    }
                    PiliScheme.routePushFromUrl(
                      nativeUri,
                      businessId: item.item?.businessId,
                      oid: item.item?.subjectId,
                    );
                  }

                  final avatar = GestureDetector(
                    onTap: () => Get.toNamed('/member?mid=${item.user?.mid}'),
                    child: NetworkImgLayer(
                      width: 45,
                      height: 45,
                      type: ImageType.avatar,
                      src: item.user?.avatar,
                    ),
                  );
                  if (PlatformUtils.isMobile) {
                    return MobileNotice(
                      avatar: avatar,
                      name: item.user?.nickname ?? '',
                      date: noticeDate(item.replyTime),
                      previous: index == 0
                          ? null
                          : noticeDate(response[index - 1].replyTime),
                      onTap: onTap,
                      onDelete: item.id == null ? null : onLongPress,
                      content: item.item?.sourceContent,
                      action: [
                        if (item.isMulti == 1) context.l10n.messagesAndOthers,
                        context.l10n.messagesCommentsOnMyItem(
                          item.item?.business ?? '',
                          (item.counts ?? 1).toString(),
                        ),
                      ].join(),
                      quote:
                          {
                                item.item?.targetReplyContent,
                                item.item?.rootReplyContent,
                              }
                              .whereType<String>()
                              .where((line) => line.trim().isNotEmpty)
                              .join('\n'),
                    );
                  }
                  return ListTile(
                    safeArea: true,
                    onTap: onTap,
                    onLongPress: onLongPress,
                    onSecondaryTap: onLongPress,
                    leading: avatar,
                    title: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: "${item.user?.nickname}",
                            style: theme.textTheme.titleSmall!.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          if (item.isMulti == 1)
                            TextSpan(
                              text: context.l10n.messagesAndOthers,
                              style: theme.textTheme.titleSmall!.copyWith(
                                fontSize: 12,
                              ),
                            ),
                          TextSpan(
                            text: context.l10n.messagesCommentsOnMyItem(
                              item.item?.business ?? '',
                              item.counts.toString(),
                            ),
                            style: theme.textTheme.titleSmall!.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Text(
                          item.item?.sourceContent ?? "",
                          style: theme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 4),
                        if (item.item?.targetReplyContent != null &&
                            item.item?.targetReplyContent != "")
                          Text(
                            "| ${item.item?.targetReplyContent}",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium!.copyWith(
                              color: theme.colorScheme.outline,
                              height: 1.5,
                            ),
                          ),
                        if (item.item?.rootReplyContent != null &&
                            item.item?.rootReplyContent != "")
                          Text(
                            " | ${item.item?.rootReplyContent}",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium!.copyWith(
                              color: theme.colorScheme.outline,
                              height: 1.5,
                            ),
                          ),
                        Text(
                          DateFormatUtils.dateFormat(item.replyTime),
                          style: theme.textTheme.bodyMedium!.copyWith(
                            fontSize: 13,
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      ],
                    ),
                  );
                },
                separatorBuilder: (context, index) => divider,
              )
            : HttpError(onReload: _replyMeController.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _replyMeController.onReload,
      ),
    };
  }
}
