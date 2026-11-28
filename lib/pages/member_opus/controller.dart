import 'package:ex_piliplus/grpc/bilibili/app/dynamic/v2.pb.dart'
    show OpusSpaceFlowResp, OpusFlowItem, SectionOpusCollection;
import 'package:ex_piliplus/grpc/space.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/space/space/tab2.dart';
import 'package:ex_piliplus/pages/common/common_list_controller.dart';
import 'package:ex_piliplus/pages/member/controller.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:get/get.dart';

class MemberOpusController
    extends CommonListController<OpusSpaceFlowResp, OpusFlowItem> {
  MemberOpusController({
    required this.heroTag,
    required this.mid,
  });

  final String? heroTag;
  final int mid;

  String? next;
  late Rx<SpaceTabFilter> type;
  List<SpaceTabFilter>? filter;
  SectionOpusCollection? collection;

  @override
  void onInit() {
    super.onInit();
    type = SpaceTabFilter(
      text: Get.context!.l10n.memberAllPosts,
      meta: 'all',
      tabName: Get.context!.l10n.memberPosts,
    ).obs;
    filter = Get.find<MemberController>(tag: heroTag).tab2
        ?.firstWhereOrNull((e) => e.param == 'contribute')
        ?.items
        ?.firstWhereOrNull((e) => e.param == 'opus')
        ?.filter;
    queryData();
  }

  @override
  Future<void> onRefresh() {
    next = null;
    collection = null;
    return super.onRefresh();
  }

  @override
  List<OpusFlowItem>? getDataList(OpusSpaceFlowResp response) {
    final next = response.nextPage.next;
    if (next.isNotEmpty) {
      this.next = next;
    } else {
      isEnd = true;
    }
    return response.itemList;
  }

  @override
  bool customHandleResponse(
    bool isRefresh,
    Success<OpusSpaceFlowResp> response,
  ) {
    if (isRefresh && response.response.hasHostUpOpusCollection()) {
      collection = response.response.hostUpOpusCollection;
    }
    return super.customHandleResponse(isRefresh, response);
  }

  @override
  Future<LoadingState<OpusSpaceFlowResp>> customGetData() =>
      SpaceGrpc.opusSpaceFlow(
        hostMid: mid,
        next: next,
        filterType: type.value.meta,
      );

  void onCollapseCollection() {
    try {
      final outerController = Get.find<MemberController>(tag: heroTag)
          .scrollKey
          .currentState!
          .outerController;
      outerController.jumpTo(outerController.offset);
    } catch (_) {
      if (kDebugMode) rethrow;
    }
  }
}
