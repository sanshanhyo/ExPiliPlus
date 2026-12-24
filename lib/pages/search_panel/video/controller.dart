import 'package:ex_piliplus/pages/search_result/mobile_filters.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'dart:math';

import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/search/video_search_type.dart';
import 'package:ex_piliplus/models/search/result.dart';
import 'package:ex_piliplus/pages/search/widgets/search_text.dart';
import 'package:ex_piliplus/pages/search_panel/controller.dart';
import 'package:ex_piliplus/pages/search_panel/video/desktop_filters.dart';
import 'package:ex_piliplus/utils/app_scheme.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/id_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

mixin SearchVideoMixin on SearchVideoController {
  late bool _hasJump2Video = false;

  @override
  void onInit() {
    super.onInit();
    _jump2Video();
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<SearchVideoData> response) {
    if (isRefresh && !_hasJump2Video && isActivePanel) {
      _hasJump2Video = true;
      _onPushDetail(response.response.list);
    }
    return super.customHandleResponse(isRefresh, response);
  }

  void _onPushDetail(List<SearchVideoItemModel>? resultList) {
    try {
      final aid = int.tryParse(keyword);
      if (aid != null && resultList?.firstOrNull?.aid == aid) {
        PiliScheme.videoPush(aid, null, showDialog: false);
      }
    } catch (_) {}
  }

  void _jump2Video() {
    if (IdUtils.avRegexExact.hasMatch(keyword)) {
      _hasJump2Video = true;
      PiliScheme.videoPush(
        int.parse(keyword.substring(2)),
        null,
        showDialog: false,
      );
    } else if (IdUtils.bvRegexExact.hasMatch(keyword)) {
      _hasJump2Video = true;
      PiliScheme.videoPush(null, keyword, showDialog: false);
    }
  }
}

class SearchVideoController
    extends SearchPanelController<SearchVideoData, SearchVideoItemModel> {
  SearchVideoController({
    required super.keyword,
    required super.searchType,
    required super.tag,
    this.desktop = false,
  });

  final bool desktop;

  @override
  void onInit() {
    if (!desktop) super.onInit();
    videoDurationType = .all;
    videoZoneType = .all;
    DateTime now = DateTime.now();
    pubBeginDate = DateTime(now.year, now.month, 1, 0, 0, 0);
    pubEndDate = DateTime(now.year, now.month, now.day, 23, 59, 59);
    if (desktop) super.onInit();
  }

  @override
  List<SearchVideoItemModel>? getDataList(SearchVideoData response) {
    return response.list;
  }

  final Rx<ArchiveFilterType> selectedType = ArchiveFilterType.totalrank.obs;
  VideoPubTimeType? pubTimeType = VideoPubTimeType.all;
  late DateTime pubBeginDate;
  late DateTime pubEndDate;
  bool customPubBeginDate = false;
  bool customPubEndDate = false;

  final desktopFilters = const DesktopSearchFilters().obs;
  Future<void>? _desktopRequest;
  Future<void>? _desktopReload;
  bool _desktopReloadPending = false;

  Future<void> selectDesktopOrder(ArchiveFilterType type) {
    if (selectedType.value == type) return Future.value();
    selectedType.value = type;
    return _requestDesktopReload();
  }

  Future<void> applyDesktopFilters(DesktopSearchFilters filters) {
    if (desktopFilters.value == filters) return Future.value();
    desktopFilters.value = filters;
    return _requestDesktopReload();
  }

  Future<void> _requestDesktopReload() {
    _desktopReloadPending = true;
    return _desktopReload ??= _reloadDesktop().whenComplete(() {
      _desktopReload = null;
    });
  }

  Future<void> _reloadDesktop() async {
    do {
      while (_desktopRequest != null) {
        await _desktopRequest;
      }
      if (isClosed) return;
      _desktopReloadPending = false;
      final sort = selectedType.value;
      final filters = desktopFilters.value;
      order = sort == .totalrank ? '' : sort.name;
      videoDurationType = filters.duration;
      videoZoneType = filters.zone;
      final (from, to) = filters.queryRange(DateTime.now());
      pubBegin = from;
      pubEnd = to;
      await super.onReload();
    } while (_desktopReloadPending);
  }

  // Never clear the list while the outstanding request can only append.
  // Keyboard refresh, filter and sort changes share one queued first page.
  @override
  Future<void> onReload() =>
      desktop ? _requestDesktopReload() : super.onReload();

  @override
  Future<void> onRefresh() {
    if (desktop && _desktopRequest != null) return _requestDesktopReload();
    return super.onRefresh();
  }

  @override
  Future<void> onLoadMore() {
    if (desktop && _desktopReloadPending) return Future.value();
    return super.onLoadMore();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (!desktop) return super.queryData(isRefresh);
    if (isClosed) return Future.value();
    return _desktopRequest ??= _queryDesktop(isRefresh);
  }

  Future<void> _queryDesktop(bool isRefresh) async {
    try {
      await super.queryData(isRefresh);
    } catch (error) {
      if (!isClosed && isRefresh) loadingState.value = Error(error.toString());
    } finally {
      isLoading = false;
      _desktopRequest = null;
    }
  }

  void onShowFilterDialog(BuildContext context) {
    if (PlatformUtils.isMobile) {
      showMobileResultFilters(context, this);
      return;
    }
    showGlassSheet(
      kind: SheetKind.actions,
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxWidth: min(640, MediaQuery.shortestSideOf(context)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          final theme = Theme.of(context);
          Widget dateWidget([bool isFirst = true]) {
            final enable =
                pubTimeType == null &&
                (isFirst ? customPubBeginDate : customPubEndDate);
            return SearchText(
              text: DateFormatUtils.longFormat.format(
                isFirst ? pubBeginDate : pubEndDate,
              ),
              textAlign: TextAlign.center,
              onTap: (text) {
                showDatePicker(
                  context: context,
                  initialDate: isFirst ? pubBeginDate : pubEndDate,
                  firstDate: isFirst ? DateTime(2009, 6, 26) : pubBeginDate,
                  lastDate: isFirst ? pubEndDate : DateTime.now(),
                ).then((selectedDate) {
                  if (selectedDate != null) {
                    if (isFirst) {
                      customPubBeginDate = true;
                      pubBeginDate = selectedDate;
                    } else {
                      customPubEndDate = true;
                      pubEndDate = selectedDate;
                    }
                    pubTimeType = null;
                    SmartDialog.dismiss();
                    pubBegin =
                        DateTime(
                          pubBeginDate.year,
                          pubBeginDate.month,
                          pubBeginDate.day,
                          0,
                          0,
                          0,
                        ).millisecondsSinceEpoch ~/
                        1000;
                    pubEnd =
                        DateTime(
                          pubEndDate.year,
                          pubEndDate.month,
                          pubEndDate.day,
                          23,
                          59,
                          59,
                        ).millisecondsSinceEpoch ~/
                        1000;
                    setState(() {});
                    onSortSearch(getBack: false);
                  }
                });
              },
              bgColor: enable
                  ? theme.colorScheme.secondaryContainer
                  : theme.colorScheme.outline.withValues(alpha: 0.1),
              textColor: enable
                  ? theme.colorScheme.onSecondaryContainer
                  : theme.colorScheme.outline.withValues(alpha: 0.8),
            );
          }

          return SingleChildScrollView(
            padding: EdgeInsets.only(
              top: 20,
              left: 16,
              right: 16,
              bottom: 100 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 10),
                Text(
                  context.l10n.searchPublishedTime,
                  style: const TextStyle(fontSize: 16),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: VideoPubTimeType.values.map(
                    (e) {
                      final isCurr = e == pubTimeType;
                      return SearchText(
                        text: e.localizedLabel(context.l10n),
                        onTap: (text) {
                          pubTimeType = e;
                          DateTime now = DateTime.now();
                          if (e == VideoPubTimeType.all) {
                            pubBegin = null;
                            pubEnd = null;
                          } else {
                            pubBegin =
                                DateTime(
                                  now.year,
                                  now.month,
                                  now.day -
                                      (e == VideoPubTimeType.day
                                          ? 0
                                          : e == VideoPubTimeType.week
                                          ? 6
                                          : 179),
                                  0,
                                  0,
                                  0,
                                ).millisecondsSinceEpoch ~/
                                1000;
                            pubEnd =
                                DateTime(
                                  now.year,
                                  now.month,
                                  now.day,
                                  23,
                                  59,
                                  59,
                                ).millisecondsSinceEpoch ~/
                                1000;
                          }
                          onSortSearch();
                        },
                        bgColor: isCurr
                            ? theme.colorScheme.secondaryContainer
                            : null,
                        textColor: isCurr
                            ? theme.colorScheme.onSecondaryContainer
                            : null,
                      );
                    },
                  ).toList(),
                ),
                const SizedBox(height: 8),
                Row(
                  spacing: 8,
                  children: [
                    Expanded(child: dateWidget()),
                    Text(
                      context.l10n.searchDateTo,
                      style: const TextStyle(fontSize: 13),
                    ),
                    Expanded(child: dateWidget(false)),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  context.l10n.searchContentDuration,
                  style: const TextStyle(fontSize: 16),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: VideoDurationType.values.map(
                    (e) {
                      final isCurr = e == videoDurationType;
                      return SearchText(
                        text: e.localizedLabel(context.l10n),
                        onTap: (_) {
                          videoDurationType = e;
                          onSortSearch(label: e.localizedLabel(context.l10n));
                        },
                        bgColor: isCurr
                            ? theme.colorScheme.secondaryContainer
                            : null,
                        textColor: isCurr
                            ? theme.colorScheme.onSecondaryContainer
                            : null,
                      );
                    },
                  ).toList(),
                ),
                const SizedBox(height: 20),
                Text(
                  context.l10n.searchContentZone,
                  style: const TextStyle(fontSize: 16),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: VideoZoneType.values.map(
                    (e) {
                      final isCurr = e == videoZoneType;
                      return SearchText(
                        text: e.localizedLabel(context.l10n),
                        onTap: (_) {
                          videoZoneType = e;
                          onSortSearch(label: e.localizedLabel(context.l10n));
                        },
                        bgColor: isCurr
                            ? theme.colorScheme.secondaryContainer
                            : null,
                        textColor: isCurr
                            ? theme.colorScheme.onSecondaryContainer
                            : null,
                      );
                    },
                  ).toList(),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
