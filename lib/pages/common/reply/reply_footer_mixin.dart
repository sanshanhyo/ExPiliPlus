import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show FoldCard;
import 'package:ex_piliplus/pages/common/reply/fold/reply_fold_mixin.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

mixin ReplyFooterMixin<T extends StatefulWidget, R> on State<T> {
  late EdgeInsets padding;
  ColorScheme get colorScheme;
  BaseReplyFoldMixin<R> get controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    padding = MediaQuery.viewPaddingOf(context);
    controller.followedUploaderDebug.attach(_showFollowedUploaderDebug);
  }

  void _showFollowedUploaderDebug(int count) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !Pref.replyFollowedUploaderDebug ||
          !TickerMode.valuesOf(context).enabled ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      SmartDialog.showToast(
        context.l10n.replyFollowedUploaderDebugSummary(count),
      );
    });
  }

  @override
  void dispose() {
    controller.followedUploaderDebug.detach(_showFollowedUploaderDebug);
    super.dispose();
  }

  Widget buildFooter() {
    if (controller.networkFailure.value != null) {
      return Center(
        child: TextButton(
          onPressed: controller.retryComments,
          child: Text(context.l10n.commonTapToRetry),
        ),
      );
    }
    final fold = controller.foldCard;
    if (controller.loadMorePaused) {
      return Column(
        mainAxisSize: .min,
        children: [
          Container(
            height: 125,
            alignment: .center,
            margin: .only(bottom: padding.bottom),
            child: TextButton(
              onPressed: controller.loadNextCommentsPage,
              child: Text(context.l10n.aiCommentFilterLoadNext),
            ),
          ),
          if (fold != null) _buildFoldItem(fold),
        ],
      );
    }
    if (fold != null) return _buildFoldItem(fold);

    controller.onLoadMore();
    return buildEndItem();
  }

  Widget _buildFoldItem(FoldCard fold) {
    return Container(
      height: 125,
      alignment: .topCenter,
      margin: .only(bottom: padding.bottom),
      child: Material(
        type: .transparency,
        child: InkWell(
          onTap: controller.loadFoldList,
          child: SizedBox(
            width: .infinity,
            child: Padding(
              padding: const .symmetric(vertical: 12),
              child: Text(
                fold.bottomText,
                textAlign: .center,
                style: TextStyle(fontSize: 12, color: colorScheme.outline),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget buildEndItem() {
    return Container(
      height: 125,
      alignment: .center,
      margin: .only(bottom: padding.bottom),
      child: Text(
        controller.isEnd ? '没有更多了' : '加载中...',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: colorScheme.outline),
      ),
    );
  }

  Widget emptyWidget() {
    if (controller.loadMorePaused) {
      return SliverMainAxisGroup(
        slivers: [
          HttpError(
            errMsg: context.l10n.aiCommentFilterPageHidden,
            btnText: context.l10n.aiCommentFilterLoadNext,
            onReload: controller.loadNextCommentsPage,
          ),
          if (controller.foldCard case final fold?)
            SliverToBoxAdapter(child: _buildFoldItem(fold)),
        ],
      );
    }
    return HttpError(
      errMsg: context.l10n.replyNoCommentsYet,
      onReload: controller.onReload,
    );
  }
}
