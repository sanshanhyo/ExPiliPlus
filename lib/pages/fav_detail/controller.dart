import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/http/fav.dart';
import 'package:yuri/services/lua/lua_discovery.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/fav_order_type.dart';
import 'package:yuri/models/common/video/source_type.dart';
import 'package:yuri/models_new/fav/fav_detail/data.dart';
import 'package:yuri/models_new/fav/fav_detail/media.dart';
import 'package:yuri/models_new/fav/fav_folder/list.dart';
import 'package:yuri/pages/common/common_list_controller.dart';
import 'package:yuri/pages/common/multi_select/base.dart';
import 'package:yuri/pages/common/multi_select/multi_select_controller.dart';
import 'package:yuri/pages/common/page_order/page_order_mixin.dart';
import 'package:yuri/pages/fav_sort/view.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/extension/scroll_controller_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';

import 'dart:async';

import 'package:flutter/widgets.dart' show Text, ValueChanged, Widget;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

mixin BaseFavController
    on
        CommonListController<FavDetailData, FavDetailItemModel>,
        DeleteItemMixin<FavDetailData, FavDetailItemModel> {
  bool get isOwner;
  int get mediaId;

  ValueChanged<int>? updateCount;

  void onViewFav(FavDetailItemModel item, int? index);

  Future<void> onCancelFav(int index, int id, int type) async {
    final res = await FavHttp.favVideo(
      resources: '$id:$type',
      delIds: mediaId.toString(),
    );
    if (res.isSuccess) {
      if (isClosed) return;
      final items = loadingState.value.dataOrNull;
      final currentIndex =
          items?.indexWhere(
            (item) => item.id == id && item.type == type,
          ) ??
          -1;
      if (currentIndex != -1) {
        items!.removeAt(currentIndex);
        loadingState.refresh();
        updateCount?.call(1);
      }
      if (Get.context case final context? when context.mounted) {
        SmartDialog.showToast(context.l10n.favoriteRemoved);
      }
    } else {
      res.toast();
    }
  }

  @override
  void onRemove() {
    showConfirmDialog(
      context: Get.context!,
      title: Text(Get.context!.l10n.commonNotice),
      content: Text(Get.context!.l10n.favoriteRemoveSelectedConfirm),
      onConfirm: () async {
        final removeList = allChecked.toSet();
        final res = await FavHttp.favVideo(
          resources: removeList
              .map((item) => '${item.id}:${item.type}')
              .join(','),
          delIds: mediaId.toString(),
        );
        if (res.isSuccess) {
          updateCount?.call(removeList.length);
          afterDelete(removeList);
          SmartDialog.showToast(Get.context!.l10n.favoriteRemoved);
        } else {
          res.toast();
        }
      },
    );
  }
}

class FavDetailController
    extends MultiSelectController<FavDetailData, FavDetailItemModel>
    with BaseFavController, PageOrderMixin, LuaDiscoveryPaging {
  FavDetailController({this.initialMediaId, this.initialHeroTag});

  final int? initialMediaId;
  final String? initialHeroTag;

  @override
  late int mediaId;
  late String heroTag;
  final Rx<FavFolderInfo> folderInfo = FavFolderInfo().obs;
  final RxBool _isOwner = false.obs;
  final Rx<FavOrderType> order = FavOrderType.mtime.obs;

  @override
  bool get isOwner => _isOwner.value;

  late final account = Accounts.main;

  late double dx = 0;
  late final RxBool isPlayAll = Pref.enablePlayAll.obs;

  void setIsPlayAll(bool isPlayAll) {
    if (this.isPlayAll.value == isPlayAll) return;
    this.isPlayAll.value = isPlayAll;
    GStorage.setting.put(SettingBoxKey.enablePlayAll, isPlayAll);
  }

  @override
  int get count => folderInfo.value.mediaCount;

  @override
  int get ps => _ps;

  static const _ps = 20;

  @override
  void onInit() {
    super.onInit();

    mediaId = initialMediaId ?? int.parse(Get.parameters['mediaId']!);
    heroTag = initialHeroTag ?? Get.parameters['heroTag']!;

    queryData();
  }

  @override
  bool get hasFooter => true;

  @override
  List<FavDetailItemModel>? getDataList(FavDetailData response) {
    if (pageDesc) {
      if (page == 1) {
        isEnd = true;
      }
    } else if (response.hasMore == false) {
      isEnd = true;
    }
    return discoveryRows(response, response.medias);
  }

  @override
  void checkIsEnd(int length) {
    if (serverLength(length) >= folderInfo.value.mediaCount) {
      isEnd = true;
    }
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<FavDetailData> response) {
    if (isRefresh) {
      FavDetailData data = response.response;
      folderInfo.value = data.info!;
      _isOwner.value = data.info?.mid == account.mid;
    }
    return false;
  }

  @override
  ValueChanged<int>? get updateCount =>
      (count) => folderInfo
        ..value.mediaCount -= count
        ..refresh();

  @override
  Future<LoadingState<FavDetailData>> customGetData() => LuaDiscovery.display(
    FavHttp.userFavFolderDetail(
      pn: page,
      ps: _ps,
      mediaId: mediaId,
      order: order.value,
      pageDesc: pageDesc,
    ),
    'favorites',
  );

  void toViewPlayAll() {
    if (loadingState.value case Success(:final response)) {
      if (response == null || response.isEmpty) return;

      for (FavDetailItemModel element in response) {
        if (element.ugc?.firstCid == null) {
          continue;
        } else {
          onViewFav(element, null);
          break;
        }
      }
    }
  }

  @override
  Future<void> onReload() {
    scrollController.jumpToTop();
    return super.onReload();
  }

  Future<void> onFav(bool isFav) async {
    if (!account.isLogin) {
      SmartDialog.showToast(Get.context!.l10n.accountPleaseSignIn);
      return;
    }
    final res = isFav
        ? await FavHttp.unfavFavFolder(mediaId)
        : await FavHttp.favFavFolder(mediaId);

    if (res.isSuccess) {
      folderInfo
        ..value.favState = isFav ? 0 : 1
        ..refresh();
      SmartDialog.showToast(
        isFav
            ? Get.context!.l10n.favoriteFolderRemoved
            : Get.context!.l10n.favoriteFolderAdded,
      );
    } else {
      res.toast();
    }
  }

  Future<void> cleanFav() async {
    final res = await FavHttp.cleanFav(mediaId: mediaId);
    if (res.isSuccess) {
      SmartDialog.showToast(Get.context!.l10n.favoriteClearSucceeded);
      Future.delayed(const Duration(milliseconds: 200), onReload);
    } else {
      res.toast();
    }
  }

  void onSort({ValueChanged<Widget>? openPage}) {
    if (loadingState.value case Success(:final response)) {
      if (response != null && response.isNotEmpty) {
        if (folderInfo.value.mediaCount > 1000) {
          SmartDialog.showToast(Get.context!.l10n.favoriteTooManyToSort);
          return;
        }
        final page = FavSortPage(favDetailController: this);
        if (openPage == null) {
          MobilePageRoute.open<void>(page);
        } else {
          openPage(page);
        }
      }
    }
  }

  @override
  void onViewFav(FavDetailItemModel item, int? index) {
    final folder = folderInfo.value;
    // TODO: dimension
    PageUtils.toVideoPage(
      bvid: item.bvid,
      cid: item.ugc!.firstCid!,
      cover: item.cover,
      title: item.title,
      extraArguments: index == null || isPlayAll.value
          ? {
              'sourceType': SourceType.fav,
              'mediaId': folder.id,
              'oid': item.id,
              'favTitle': folder.title,
              'count': folder.mediaCount,
              'desc': !pageDesc,
              if (index != null) 'isContinuePlaying': index != 0,
              'isOwner': isOwner,
            }
          : null,
    );
  }
}
