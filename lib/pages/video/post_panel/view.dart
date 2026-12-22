import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';

import 'dart:async';
import 'dart:math';

import 'package:ex_piliplus/common/widgets/button/icon_button.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/common/widgets/pair.dart';
import 'package:ex_piliplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:ex_piliplus/common/widgets/view_insets_safe_area.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/sponsor_block.dart';
import 'package:ex_piliplus/models/common/sponsor_block/action_type.dart';
import 'package:ex_piliplus/models/common/sponsor_block/post_segment_model.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_type.dart';
import 'package:ex_piliplus/pages/common/slide/common_slide_page.dart';
import 'package:ex_piliplus/pages/video/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/widgets/popup_menu_text.dart';
import 'package:ex_piliplus/utils/duration_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class PostPanel extends CommonSlidePage {
  const PostPanel({
    super.key,
    super.enableSlide,
    required this.videoDetailController,
    required this.plPlayerController,
  });

  final VideoDetailController videoDetailController;
  final PlPlayerController plPlayerController;

  @override
  State<PostPanel> createState() => _PostPanelState();

  static void updateSegment({
    required bool isFirst,
    required PostSegmentModel item,
    required double value,
  }) {
    if (isFirst) {
      item.segment.first = value;
    } else {
      item.segment.second = value;
    }
    if (item.category == SegmentType.poi_highlight ||
        item.actionType == ActionType.full) {
      item.segment.second = value;
    }
  }

  static Widget segmentWidget(
    ThemeData theme, {
    required PostSegmentModel item,
    required double Function() currentPos, // get real-time pos
    required double videoDuration,
  }) {
    Widget segment(bool isFirst) => Builder(
      builder: (context) {
        String value = DurationUtils.formatDuration(
          isFirst ? item.segment.first : item.segment.second,
        );
        return Row(
          spacing: 5,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isFirst
                  ? context.l10n.videoSegmentStart(value)
                  : context.l10n.videoSegmentEnd(value),
            ),
            iconButton(
              context: context,
              size: 26,
              tooltip: context.l10n.videoSegmentSetCurrent,
              icon: const Icon(Icons.my_location),
              onPressed: () {
                updateSegment(
                  isFirst: isFirst,
                  item: item,
                  value: currentPos(),
                );
                (context as Element).markNeedsBuild();
              },
            ),
            iconButton(
              context: context,
              size: 26,
              tooltip: isFirst
                  ? context.l10n.videoSegmentVideoStart
                  : context.l10n.videoSegmentVideoEnd,
              icon: isFirst
                  ? const Icon(Icons.first_page)
                  : const Icon(Icons.last_page),
              onPressed: () {
                updateSegment(
                  isFirst: isFirst,
                  item: item,
                  value: isFirst ? 0 : videoDuration,
                );
                (context as Element).markNeedsBuild();
              },
            ),
            iconButton(
              context: context,
              size: 26,
              tooltip: context.l10n.commonEdit,
              icon: const Icon(Icons.edit),
              onPressed: () async {
                String initV = value;
                final String? res;
                final textField = TextFormField(
                  initialValue: value,
                  autofocus: true,
                  textInputAction: .done,
                  onChanged: (value) => initV = value,
                  decoration: PlatformUtils.isMobile
                      ? const InputDecoration(
                          border: .none,
                          isDense: true,
                          contentPadding: .zero,
                        )
                      : null,
                  onFieldSubmitted: (value) => Get.back(result: initV),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[\d:.]+')),
                  ],
                );
                if (PlatformUtils.isDesktop || MediaQuery.isTabletOf(context)) {
                  res = await showGlassDialog<String>(
                    context: context,
                    builder: (context) => AlertDialog(
                      content: textField,
                      title: Text(
                        isFirst
                            ? context.l10n.videoSegmentStart('')
                            : context.l10n.videoSegmentEnd(''),
                        style: const TextStyle(fontSize: 16),
                      ),
                      contentPadding: const .fromLTRB(24, 6, 24, 16),
                      actions: [
                        TextButton(
                          onPressed: Get.back,
                          child: Text(
                            context.l10n.commonCancel,
                            style: TextStyle(color: theme.colorScheme.outline),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Get.back(result: initV),
                          child: Text(context.l10n.commonConfirm),
                        ),
                      ],
                    ),
                  );
                } else {
                  res = await showGlassSheet<String>(
                    context: context,
                    useSafeArea: true,
                    isScrollControlled: true,
                    constraints: const BoxConstraints(maxWidth: 450),
                    builder: (context) {
                      final colorScheme = ColorScheme.of(context);
                      return Padding(
                        padding: const .symmetric(horizontal: 16, vertical: 10),
                        child: ViewInsetsSafeArea(
                          child: SafeArea(
                            bottom: true,
                            child: Row(
                              spacing: 10,
                              mainAxisSize: .min,
                              children: [
                                Text(
                                  isFirst
                                      ? context.l10n.videoSegmentStart('')
                                      : context.l10n.videoSegmentEnd(''),
                                ),
                                Expanded(child: textField),
                                iconButton(
                                  size: 34,
                                  iconSize: 19,
                                  tooltip: context.l10n.commonCancel,
                                  onPressed: Get.back,
                                  iconColor: colorScheme.outline,
                                  bgColor: colorScheme.onInverseSurface,
                                  icon: const Icon(Icons.clear),
                                ),
                                iconButton(
                                  size: 34,
                                  iconSize: 19,
                                  tooltip: context.l10n.commonConfirm,
                                  onPressed: () => Get.back(result: initV),
                                  iconColor: colorScheme.onSecondaryContainer,
                                  bgColor: colorScheme.secondaryContainer,
                                  icon: const Icon(Icons.check),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                }
                if (res != null) {
                  try {
                    List<num> split = res
                        .split(':')
                        .reversed
                        .map(num.parse)
                        .toList();
                    double duration = 0;
                    for (int i = 0; i < split.length; i++) {
                      duration += split[i] * pow(60, i);
                    }
                    if (duration <= videoDuration) {
                      updateSegment(
                        isFirst: isFirst,
                        item: item,
                        value: duration,
                      );
                      (context as Element).markNeedsBuild();
                    }
                  } catch (e) {
                    if (kDebugMode) debugPrint(e.toString());
                  }
                }
              },
            ),
          ],
        );
      },
    );

    if (item.category != SegmentType.poi_highlight) {
      return Wrap(
        runSpacing: 8,
        spacing: 16,
        children: [segment(true), segment(false)],
      );
    }
    return segment(true);
  }
}

class _PostPanelState extends State<PostPanel>
    with SingleTickerProviderStateMixin, CommonSlideMixin {
  late final VideoDetailController videoDetailController =
      widget.videoDetailController;
  late final PlPlayerController plPlayerController = widget.plPlayerController;
  late final List<PostSegmentModel> list = videoDetailController.postList;
  late final String _bvid;
  late final int _cid;
  bool _posting = false;

  @override
  void initState() {
    super.initState();
    _bvid = videoDetailController.bvid;
    _cid = videoDetailController.cid.value;
  }

  bool get _isCurrentPart =>
      videoDetailController.hasCurrentPlaybackSource &&
      videoDetailController.bvid == _bvid &&
      videoDetailController.cid.value == _cid &&
      plPlayerController.enableSponsorBlock;

  double get videoDuration => plPlayerController.durationInMilliseconds / 1000;

  double currentPos() => plPlayerController.positionInMilliseconds / 1000;

  late double bottom;

  @override
  Widget buildPage() {
    return SimpleScaffold(
      appBar: SizedBox(
        height: 45,
        child: Row(
          children: [
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                context.l10n.playerSubmitSegment,
                style: const TextStyle(fontSize: 16),
              ),
            ),
            iconButton(
              size: 32,
              context: context,
              tooltip: context.l10n.videoSegmentAdd,
              onPressed: () {
                if (_posting || !_isCurrentPart) return;
                setState(() {
                  list.insert(
                    0,
                    PostSegmentModel(
                      segment: Pair(
                        first: 0,
                        second: currentPos(),
                      ),
                      category: SegmentType.sponsor,
                      actionType: ActionType.skip,
                    ),
                  );
                });
              },
              icon: const Icon(Icons.add),
            ),
            const SizedBox(width: 10),
            iconButton(
              size: 32,
              context: context,
              tooltip: context.l10n.commonClose,
              onPressed: Get.back,
              icon: const Icon(Icons.close),
            ),
            const SizedBox(width: 16),
          ],
        ),
      ),
      body: AbsorbPointer(
        absorbing: _posting,
        child: enableSlide ? slideList() : buildList(),
      ),
      fab: list.isEmpty
          ? null
          : Padding(
              padding: .only(
                right: kFloatingActionButtonMargin,
                bottom: kFloatingActionButtonMargin + bottom,
              ),
              child: FloatingActionButton(
                tooltip: context.l10n.commonSubmit,
                onPressed: _posting
                    ? null
                    : () => showGlassDialog(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text(
                            context.l10n.videoSegmentConfirmBeforeSubmit,
                          ),
                          actions: [
                            TextButton(
                              onPressed: Get.back,
                              child: Text(
                                context.l10n.commonCancel,
                                style: TextStyle(
                                  color: theme.colorScheme.outline,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                Navigator.of(context).pop();
                                unawaited(_onPost());
                              },
                              child: Text(
                                context.l10n.videoSegmentConfirmSubmit,
                              ),
                            ),
                          ],
                        ),
                      ),
                child: const Icon(Icons.check),
              ),
            ),
    );
  }

  late Key _key;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = PrimaryScrollController.of(context);
    _key = ValueKey(controller.hashCode);
    bottom = MediaQuery.viewPaddingOf(context).bottom;
  }

  @override
  Widget buildList() {
    if (list.isEmpty) {
      return scrollableError;
    }
    return ListView.builder(
      key: _key,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: 88 + bottom),
      itemCount: list.length,
      itemBuilder: (context, index) {
        return _buildItem(index, list[index]);
      },
    );
  }

  Future<void> _onPost() async {
    if (_posting || !_isCurrentPart || list.isEmpty) return;
    final l10n = context.l10n;
    setState(() => _posting = true);
    final res = await SponsorBlock.postSkipSegments(
      bvid: _bvid,
      cid: _cid,
      videoDuration: videoDuration,
      segments: list,
    );

    if (!mounted) return;
    setState(() => _posting = false);
    if (!_isCurrentPart) return;
    if (res case Success(:final response)) {
      list.clear();
      videoDetailController.handleSBData(response);
      if (videoDetailController.blockListener == null) {
        videoDetailController.initSkip();
      }
      Get.back();
      SmartDialog.showToast(l10n.commonSubmitSucceeded);
    } else {
      SmartDialog.showToast(l10n.commonSubmitFailed(res.toString()));
    }
  }

  Widget _buildItem(int index, PostSegmentModel item) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 5,
          ),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.onInverseSurface,
            borderRadius: const BorderRadius.all(Radius.circular(12)),
          ),
          child: Builder(
            builder: (context) => Column(
              spacing: 8,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (item.actionType != ActionType.full)
                  PostPanel.segmentWidget(
                    theme,
                    item: item,
                    currentPos: currentPos,
                    videoDuration: videoDuration,
                  ),
                Wrap(
                  runSpacing: 8,
                  spacing: 16,
                  children: [
                    PopupMenuText(
                      title: context.l10n.onboardingCategory,
                      value: () => item.category,
                      onSelected: (e) {
                        bool flag = false;
                        if (item.category == SegmentType.exclusive_access ||
                            item.category == SegmentType.poi_highlight) {
                          flag = true;
                        }
                        item.category = e;
                        List<ActionType> constraintList = e.toActionType;
                        if (!constraintList.contains(item.actionType)) {
                          item.actionType = constraintList.first;
                          flag = true;
                        }
                        switch (e) {
                          case SegmentType.poi_highlight:
                            PostPanel.updateSegment(
                              isFirst: false,
                              item: item,
                              value: item.segment.first,
                            );
                            break;
                          case SegmentType.exclusive_access:
                            PostPanel.updateSegment(
                              isFirst: true,
                              item: item,
                              value: 0,
                            );
                            break;
                          default:
                        }
                        if (flag) {
                          (context as Element).markNeedsBuild();
                        }
                        return flag;
                      },
                      itemBuilder: (context) => SegmentType.values
                          .map(
                            (e) =>
                                PopupMenuItem(value: e, child: Text(e.title)),
                          )
                          .toList(),
                      getSelectTitle: (category) => category.title,
                    ),
                    PopupMenuText(
                      title: context.l10n.videoSegmentAction,
                      value: () => item.actionType,
                      onSelected: (e) {
                        bool flag = false;
                        if (item.actionType == ActionType.full) {
                          flag = true;
                        }
                        item.actionType = e;
                        if (e == ActionType.full) {
                          flag = true;
                          PostPanel.updateSegment(
                            isFirst: true,
                            item: item,
                            value: 0,
                          );
                        }
                        if (flag) {
                          (context as Element).markNeedsBuild();
                        }
                        return flag;
                      },
                      itemBuilder: (context) => ActionType.values
                          .map(
                            (e) => PopupMenuItem(
                              enabled: item.category.toActionType.contains(e),
                              value: e,
                              child: Text(e.title),
                            ),
                          )
                          .toList(),
                      getSelectTitle: (i) => i.title,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: 0,
          right: 4,
          child: iconButton(
            context: context,
            size: 26,
            tooltip: context.l10n.commonRemove,
            icon: const Icon(Icons.clear),
            onPressed: () {
              setState(() {
                list.removeAt(index);
              });
            },
          ),
        ),
        Positioned(
          top: 0,
          left: 4,
          child: iconButton(
            context: context,
            size: 26,
            tooltip: context.l10n.commonPreview,
            icon: const Icon(Icons.preview_outlined),
            onPressed: () async {
              final player = plPlayerController.videoPlayerController;
              if (player != null) {
                final start = (item.segment.first * 1000).round();
                Future<void> seekTo() => plPlayerController.seekTo(
                  Duration(milliseconds: (item.segment.second * 1000).round()),
                );
                if (start <= 0) {
                  seekTo();
                  if (!player.state.playing) {
                    await plPlayerController.play();
                  }
                  return;
                }
                final seek = max(0, start - 2000);
                await plPlayerController.seekTo(Duration(milliseconds: seek));
                if (!player.state.playing) {
                  await plPlayerController.play();
                }
                if (start > seek) {
                  final posSub = player.stream.position.listen(
                    null,
                    cancelOnError: true,
                  );
                  final timer = Timer(
                    const Duration(seconds: 10),
                    posSub.cancel,
                  );
                  final duration = Duration(milliseconds: start);
                  posSub.onData((pos) {
                    if (pos >= duration) {
                      seekTo();
                      timer.cancel();
                      posSub.cancel();
                    }
                  });
                } else {
                  seekTo();
                }
              }
            },
          ),
        ),
      ],
    );
  }
}
