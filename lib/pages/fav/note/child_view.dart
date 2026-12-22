import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/button/icon_button.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/fav/fav_note/list.dart';
import 'package:ex_piliplus/pages/fav/note/controller.dart';
import 'package:ex_piliplus/pages/fav/note/widget/item.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class FavNoteChildPage extends StatefulWidget {
  const FavNoteChildPage({super.key, required this.isPublish});

  final bool isPublish;

  @override
  State<FavNoteChildPage> createState() => _FavNoteChildPageState();
}

class _FavNoteChildPageState extends State<FavNoteChildPage>
    with AutomaticKeepAliveClientMixin, GridMixin {
  late final FavNoteController _favNoteController;

  @override
  void initState() {
    super.initState();
    _favNoteController = Get.put(
      FavNoteController(widget.isPublish),
      tag: widget.isPublish.toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final panel = DesktopSidePanelScope.maybeOf(context);
    final theme = Theme.of(context);
    final padding = MediaQuery.viewPaddingOf(context);
    final bottomH = 50 + padding.bottom;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        refreshIndicator(
          onRefresh: _favNoteController.onRefresh,
          child: CustomScrollView(
            controller: _favNoteController.scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.only(
                  bottom: padding.bottom + (panel == null ? 100 : 60),
                ),
                sliver: Obx(
                  () =>
                      _buildBody(_favNoteController.loadingState.value, panel),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: -bottomH,
          child: Obx(
            () => AnimatedSlide(
              offset: _favNoteController.enableMultiSelect.value
                  ? const Offset(0, -1)
                  : Offset.zero,
              duration: const Duration(milliseconds: 150),
              child: Container(
                height: bottomH,
                padding: padding,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onInverseSurface,
                  border: Border(
                    top: BorderSide(
                      width: 0.5,
                      color: theme.colorScheme.outline.withValues(alpha: 0.5),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 16),
                    iconButton(
                      size: 32,
                      tooltip: context.l10n.commonCancel,
                      context: context,
                      icon: const Icon(Icons.clear),
                      onPressed: _favNoteController.onDisable,
                    ),
                    const SizedBox(width: 12),
                    Obx(
                      () => Checkbox(
                        value: _favNoteController.allSelected.value,
                        onChanged: (value) {
                          _favNoteController.handleSelect(
                            checked: !_favNoteController.allSelected.value,
                            disableSelect: false,
                          );
                        },
                      ),
                    ),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _favNoteController.handleSelect(
                        checked: !_favNoteController.allSelected.value,
                        disableSelect: false,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(
                          top: 14,
                          bottom: 14,
                          right: 12,
                        ),
                        child: Text(context.l10n.commonSelectAll),
                      ),
                    ),
                    const Spacer(),
                    FilledButton.tonal(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        if (_favNoteController.checkedCount != 0) {
                          showConfirmDialog(
                            actionType: ConfirmAction.delete,
                            context: context,
                            title: Text(
                              context.l10n.favoriteDeleteSelectedNotesConfirm,
                            ),
                            onConfirm: _favNoteController.onRemove,
                          );
                        }
                      },
                      child: Text(context.l10n.commonDelete),
                    ),
                    const SizedBox(width: 16),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBody(
    LoadingState<List<FavNoteItemModel>?> loadingState,
    DesktopSidePanelScope? panel,
  ) {
    return switch (loadingState) {
      Loading() =>
        panel == null
            ? gridSkeleton
            : gridSkeletonWith(DesktopSidePanelScope.listGridDelegate),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: panel == null
                    ? gridDelegate
                    : DesktopSidePanelScope.listGridDelegate,
                itemBuilder: (context, index) {
                  if (index == response.length - 1) {
                    _favNoteController.onLoadMore();
                  }
                  final item = response[index];
                  return FavNoteItem(
                    item: item,
                    ctr: _favNoteController,
                    onSelect: () => _favNoteController.onSelect(item),
                  );
                },
                itemCount: response.length,
              )
            : HttpError(
                scene: GlassScene.favorite,
                onReload: _favNoteController.onReload,
              ),
      Error(:final errMsg) => HttpError(
        scene: GlassScene.favorite,
        errMsg: errMsg,
        onReload: _favNoteController.onReload,
      ),
    };
  }

  @override
  bool get wantKeepAlive => true;
}
