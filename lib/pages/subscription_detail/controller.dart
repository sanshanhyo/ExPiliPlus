import 'package:ex_piliplus/http/fav.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/sub/sub/list.dart';
import 'package:ex_piliplus/models_new/sub/sub_detail/data.dart';
import 'package:ex_piliplus/models_new/sub/sub_detail/media.dart';
import 'package:ex_piliplus/pages/common/common_list_controller.dart';
import 'package:ex_piliplus/pages/common/page_order/page_order_mixin.dart';
import 'package:get/get.dart';

class SubDetailController
    extends CommonListController<SubDetailData, SubDetailItemModel>
    with PageOrderMixin {
  SubDetailController({this.initialItem, this.initialHeroTag});

  final SubItemModel? initialItem;
  final String? initialHeroTag;

  late int id;
  String? heroTag;
  SubItemModel? subInfo;

  @override
  int get count => subInfo?.mediaCount ?? 0;

  @override
  int get ps => _ps;
  static const _ps = 20;

  @override
  void onInit() {
    super.onInit();
    final item = initialItem;
    if (item == null) {
      final args = Get.arguments;
      id = args['id'];
      subInfo = args['subInfo'];
      heroTag = args['heroTag'];
    } else {
      id = item.id!;
      subInfo = item;
      heroTag = initialHeroTag;
    }

    if (count != 0) {
      updatePageOrderOnly(true);
      page = 1;
    }
    queryData();
  }

  @override
  List<SubDetailItemModel>? getDataList(SubDetailData response) {
    subInfo = response.info;
    return response.medias;
  }

  @override
  void checkIsEnd(int length) {
    if (pageDesc) {
      if (page == 1) isEnd = true;
    } else {
      final count = subInfo?.mediaCount;
      if (count != null && length >= count) {
        isEnd = true;
      }
    }
  }

  @override
  Future<LoadingState<SubDetailData>> customGetData() => FavHttp.favSeasonList(
    id: id,
    ps: _ps,
    pn: page,
    pageDesc: pageDesc,
  );
}
