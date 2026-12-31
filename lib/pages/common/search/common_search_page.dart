import 'package:yuri/pages/common/filtered_page_footer.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/common/widgets/glass_surface.dart';
import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/common/widgets/appbar/appbar.dart';
import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/common/widgets/flutter/pop_scope.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/common/widgets/view_sliver_safe_area.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/pages/common/multi_select/base.dart';
import 'package:yuri/pages/common/search/common_search_controller.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

abstract class CommonSearchPageState<S extends StatefulWidget, R, T>
    extends State<S> {
  CommonSearchController<R, T> get controller;

  bool _submitted = false;
  VoidCallback? _release;

  // Embedded searches have no independent route to own their controller.
  C ownSearch<C extends CommonSearchController<R, T>>(
    C value, {
    required String tag,
  }) {
    if (context.getInheritedWidgetOfExactType<LibrarySearchScope>() != null) {
      _release = () => Get.delete<C>(tag: tag);
    }
    return Get.put<C>(value, tag: tag);
  }

  @override
  void dispose() {
    _release?.call();
    super.dispose();
  }

  List<Widget>? get extraActions => null;

  List<Widget>? get multiSelectActions => null;

  @override
  Widget build(BuildContext context) {
    final inline = LibrarySearchScope.maybeOf(context);
    if (inline != null) {
      if (controller case final MultiSelectBase current) {
        return Obx(
          () => _inline(
            inline,
            current.enableMultiSelect.value ? current : null,
          ),
        );
      }
      return _inline(inline, null);
    }
    if (controller case final MultiSelectBase multiCtr) {
      return Obx(() {
        final enableMultiSelect = multiCtr.enableMultiSelect.value;
        return popScope(
          canPop: !enableMultiSelect,
          useLocalRoute: DesktopSidePanelScope.maybeOf(context) != null,
          onPopInvokedWithResult: (didPop, result) {
            if (enableMultiSelect) {
              multiCtr.handleSelect();
            }
          },
          child: _build(true),
        );
      });
    }
    return _build(false);
  }

  Widget _inline(LibrarySearchScope scope, MultiSelectBase? selection) {
    final l10n = context.l10n;
    final colors = ColorScheme.of(context);
    void close() {
      if (selection != null) {
        selection.handleSelect();
      } else {
        controller.focusNode.unfocus();
        scope.close();
      }
    }

    void clear() {
      controller.editController.clear();
      controller.focusNode.requestFocus();
      setState(() => _submitted = false);
    }

    void search() {
      if (controller.editController.text.trim().isEmpty) {
        clear();
        return;
      }
      controller.focusNode.unfocus();
      setState(() => _submitted = true);
      controller.onReload();
    }

    final bar = LibraryAppBar(
      leading: IconButton(
        tooltip: l10n.commonCancel,
        onPressed: close,
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
      ),
      title: selection != null
          ? Text(l10n.commonSelectedCount(selection.checkedCount))
          : TextField(
              controller: controller.editController,
              focusNode: controller.focusNode,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => search(),
              onChanged: (text) {
                if (text.isEmpty && _submitted) {
                  setState(() => _submitted = false);
                }
              },
              textAlignVertical: TextAlignVertical.center,
              decoration: glassInput(
                context,
                InputDecoration(
                  hintText: l10n.commonSearch,
                  isDense: true,
                  contentPadding: const EdgeInsetsDirectional.only(
                    start: 14,
                    top: 10,
                    bottom: 10,
                  ),
                  suffixIconConstraints: const BoxConstraints.tightFor(
                    width: 40,
                    height: 40,
                  ),
                  suffixIcon: IconButton(
                    tooltip: l10n.commonClear,
                    icon: const Icon(Icons.cancel_rounded, size: 18),
                    onPressed: () => controller.editController.text.isEmpty
                        ? close()
                        : clear(),
                  ),
                ),
                radius: 24,
              ),
            ),
      actions: selection != null
          ? [
              TextButton(
                onPressed: () => selection.handleSelect(checked: true),
                child: Text(l10n.commonSelectAll),
              ),
            ]
          : [
              IconButton(
                onPressed: search,
                tooltip: l10n.commonSearch,
                icon: const Icon(Icons.search_rounded),
              ),
              ...?extraActions,
            ],
    );
    return popScope(
      canPop: false,
      useLocalRoute: true,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) close();
      },
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            SizedBox(
              height:
                  MediaQuery.paddingOf(context).top + bar.preferredSize.height,
              child: ColoredBox(color: colors.surface, child: bar),
            ),
            Expanded(
              child: !_submitted
                  ? GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: close,
                    )
                  : ColoredBox(
                      color: colors.surface,
                      child: SafeArea(
                        top: false,
                        bottom: false,
                        child: CustomScrollView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          controller: controller.scrollController,
                          slivers: [
                            ViewSliverSafeArea(
                              sliver: Obx(
                                () => filteredPageFooter(
                                  controller,
                                  _buildBody(controller.loadingState.value),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
            if (selection != null)
              LibraryBottomBar(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    ...?multiSelectActions,
                    TextButton(
                      onPressed: selection.checkedCount > 0
                          ? selection.onRemove
                          : null,
                      child: Text(
                        l10n.commonRemove,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                  ],
                ),
              ),
            SizedBox(height: MediaQuery.viewInsetsOf(context).bottom),
          ],
        ),
      ),
    );
  }

  Widget _build(bool multiSelect) {
    return Scaffold(
      appBar: _buildBar(multiSelect),
      body: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        controller: controller.scrollController,
        slivers: [
          ViewSliverSafeArea(
            sliver: Obx(
              () => filteredPageFooter(
                controller,
                _buildBody(controller.loadingState.value),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _submit() {
    controller.onRefresh();
    // The initial state is already Loading, so the first request does not
    // trigger an Rx change until it finishes.
    if (mounted && controller.loadingState.value is Loading) setState(() {});
  }

  PreferredSizeWidget _buildBar(bool multiSelect) {
    final panel = DesktopSidePanelScope.maybeOf(context);
    final AppBar bar = AppBar(
      leading: panel?.leading(context),
      titleSpacing: panel == null ? null : 0,
      actions: [
        IconButton(
          tooltip: context.l10n.commonSearch,
          onPressed: _submit,
          icon: const Icon(Icons.search_outlined, size: 22),
        ),
        ...?extraActions,
        const SizedBox(width: 10),
      ],
      title: TextField(
        autofocus: true,
        focusNode: controller.focusNode,
        controller: controller.editController,
        textInputAction: TextInputAction.search,
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          hintText: context.l10n.commonSearch,
          visualDensity: .standard,
          border: InputBorder.none,
          suffixIcon: IconButton(
            tooltip: context.l10n.commonClear,
            icon: const Icon(Icons.clear, size: 22),
            onPressed: () {
              if (panel != null && controller.editController.text.isEmpty) {
                panel.back();
                return;
              }
              controller
                ..loadingState.value = LoadingState.loading()
                ..onClear()
                ..focusNode.requestFocus();
              if (mounted) setState(() {});
            },
          ),
        ),
        onSubmitted: (_) => _submit(),
      ),
    );
    if (multiSelect) {
      return MultiSelectAppBarWidget(
        ctr: controller as MultiSelectBase,
        actions: multiSelectActions,
        child: bar,
      );
    }
    return bar;
  }

  Widget _buildBody(LoadingState<List<T>?> loadingState) {
    return switch (loadingState) {
      Loading()
          when !controller.isLoading ||
              controller.editController.text.isEmpty =>
        const SliverToBoxAdapter(),
      Loading() => const SliverToBoxAdapter(
        child: Center(child: GlassMotion.dots()),
      ),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? buildList(response)
            : HttpError(
                scene: GlassScene.search,
                onReload: controller.onReload,
              ),
      Error(:final errMsg) => HttpError(
        scene: GlassScene.search,
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

  Widget buildList(List<T> list);
}
