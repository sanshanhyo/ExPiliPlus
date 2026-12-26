import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/common/widgets/sliver/sliver_floating_header.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/space/space_audio/item.dart';
import 'package:ex_piliplus/pages/member_audio/controller.dart';
import 'package:ex_piliplus/pages/member_audio/widgets/item.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class MemberAudio extends StatefulWidget {
  const MemberAudio({
    super.key,
    required this.heroTag,
    required this.mid,
  });

  final String? heroTag;
  final int mid;

  @override
  State<MemberAudio> createState() => _MemberAudioState();
}

class _MemberAudioState extends State<MemberAudio>
    with
        AutomaticKeepAliveClientMixin,
        GridMixin,
        LibraryLayoutMixin<MemberAudio> {
  @override
  String get libraryKey => 'memberAudio';

  late final MemberAudioController _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      MemberAudioController(widget.mid),
      tag: widget.heroTag,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colorScheme = ColorScheme.of(context);
    return refreshIndicator(
      isClampingScrollPhysics: true,
      onRefresh: _controller.onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
            ),
            sliver: Obx(
              () => _buildBody(colorScheme, _controller.loadingState.value),
            ),
          ),
        ],
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;

  Widget _buildBody(
    ColorScheme colorScheme,
    LoadingState<List<SpaceAudioItem>?> loadingState,
  ) {
    final mobile = PlatformUtils.isMobile;
    final layout = mobile ? libraryLayout : null;
    return switch (loadingState) {
      Loading() => linearLoading,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverMainAxisGroup(
                slivers: [
                  SliverFloatingHeaderWidget(
                    backgroundColor: colorScheme.surface,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 2.5, 8, 2.5),
                      child: Row(
                        children: [
                          Flexible(
                            fit: mobile ? FlexFit.tight : FlexFit.loose,
                            child: Text(
                              context.l10n.audioTrackCount(
                                _controller.totalSize ?? 0,
                              ),
                              style: const TextStyle(fontSize: 13),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: TextButton.icon(
                              style: Style.buttonStyle,
                              onPressed: _controller.toViewPlayAll,
                              icon: Icon(
                                Icons.play_circle_outline_rounded,
                                size: 16,
                                color: colorScheme.secondary,
                              ),
                              label: Text(
                                context.l10n.commonPlayAll,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.secondary,
                                ),
                              ),
                            ),
                          ),
                          if (mobile) ...[
                            const SizedBox(width: 8),
                            libraryLayoutButton(),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (layout != null)
                    LibrarySliver(
                      coverAspectRatio: 1,
                      layout: layout,
                      itemCount: response.length,
                      itemBuilder: (context, index) {
                        if (index == response.length - 1) {
                          _controller.onLoadMore();
                        }
                        return MemberAudioItem(
                          response[index],
                          layout: layout,
                          coverHeroTag:
                              'audio-${identityHashCode(this)}-${response[index].id}-$index',
                        );
                      },
                    )
                  else
                    SliverGrid.builder(
                      gridDelegate: gridDelegate,
                      itemBuilder: (context, index) {
                        if (index == response.length - 1) {
                          _controller.onLoadMore();
                        }
                        return MemberAudioItem(response[index]);
                      },
                      itemCount: response.length,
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
}
