import 'package:ex_piliplus/common/skeleton/msg_feed_top.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/flutter/list_tile.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/grpc/bilibili/app/im/v1.pbenum.dart'
    show IMSettingType;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/image_type.dart';
import 'package:ex_piliplus/models_new/msg/msg_at/item.dart';
import 'package:ex_piliplus/pages/msg_feed_top/at_me/controller.dart';
import 'package:ex_piliplus/pages/whisper_settings/view.dart';
import 'package:ex_piliplus/utils/app_scheme.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart' hide ListTile;
import 'package:get/get.dart';

class AtMePage extends StatefulWidget {
  const AtMePage({super.key});

  @override
  State<AtMePage> createState() => _AtMePageState();
}

class _AtMePageState extends State<AtMePage> {
  final AtMeController _atMeController = Get.put(AtMeController());

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final panel = DesktopSidePanelScope.maybeOf(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        leading: panel?.leading(context),
        title: Text(context.l10n.messagesMentionsMe),
        actions: [
          IconButton(
            onPressed: () => Get.to(
              const WhisperSettingsPage(
                imSettingType: IMSettingType.SETTING_TYPE_OLD_AT_ME,
              ),
            ),
            icon: Icon(
              size: 20,
              Icons.settings,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(width: 10),
        ],
      ),
      body: refreshIndicator(
        onRefresh: _atMeController.onRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.only(
                bottom:
                    MediaQuery.viewPaddingOf(context).bottom +
                    (panel != null ? 12 : 100),
              ),
              sliver: Obx(
                () => _buildBody(theme, _atMeController.loadingState.value),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    ThemeData theme,
    LoadingState<List<MsgAtItem>?> loadingState,
  ) {
    late final divider = Divider(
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
                    _atMeController.onLoadMore();
                  }
                  final item = response[index];
                  void onLongPress() => showConfirmDialog(
                    actionType: ConfirmAction.delete,
                    context: context,
                    title: Text(
                      context.l10n.messagesDeleteNotificationConfirm,
                    ),
                    onConfirm: () => _atMeController.onRemove(item.id!, index),
                  );
                  return ListTile(
                    safeArea: true,
                    onTap: () {
                      String? nativeUri = item.item?.nativeUri;
                      if (nativeUri == null ||
                          nativeUri.isEmpty ||
                          nativeUri.startsWith('?')) {
                        return;
                      }
                      PiliScheme.routePushFromUrl(nativeUri);
                    },
                    onLongPress: onLongPress,
                    onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
                    leading: GestureDetector(
                      onTap: () => Get.toNamed('/member?mid=${item.user?.mid}'),
                      child: NetworkImgLayer(
                        width: 45,
                        height: 45,
                        type: ImageType.avatar,
                        src: item.user?.avatar,
                      ),
                    ),
                    title: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: "${item.user?.nickname}",
                            style: theme.textTheme.titleSmall!.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          TextSpan(
                            text: context.l10n.messagesMentionedIn(
                              item.item?.business ?? '',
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
                        if (item.item?.sourceContent?.isNotEmpty == true) ...[
                          const SizedBox(height: 4),
                          Text(
                            item.item!.sourceContent!,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium!.copyWith(
                              color: theme.colorScheme.outline,
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          DateFormatUtils.dateFormat(item.atTime),
                          style: theme.textTheme.bodyMedium!.copyWith(
                            fontSize: 13,
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      ],
                    ),
                    trailing: item.item?.image?.isNotEmpty == true
                        ? NetworkImgLayer(
                            width: 45,
                            height: 45,
                            src: item.item?.image,
                            borderRadius: const BorderRadius.all(
                              Radius.circular(8),
                            ),
                          )
                        : null,
                  );
                },
                separatorBuilder: (context, index) => divider,
              )
            : HttpError(onReload: _atMeController.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _atMeController.onReload,
      ),
    };
  }
}
