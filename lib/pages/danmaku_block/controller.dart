import 'dart:convert';

import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/http/danmaku_block.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/dm_block_type.dart';
import 'package:yuri/models/user/danmaku_block.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:archive/archive.dart' show getCrc32;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class DanmakuBlockController extends GetxController
    with GetSingleTickerProviderStateMixin {
  late final List<RxList<SimpleRule>> rules = List.generate(
    DmBlockType.values.length,
    (_) => <SimpleRule>[].obs,
  );

  late TabController tabController;
  bool loaded = false;

  @override
  void onInit() {
    super.onInit();
    queryDanmakuFilter();
    tabController = AppTabController(length: 3, vsync: this);
  }

  @override
  void onClose() {
    tabController.dispose();
    super.onClose();
  }

  Future<void> queryDanmakuFilter() async {
    SmartDialog.showLoading(
      msg: Get.context!.l10n.danmakuSyncingRules,
    );
    final result = await DanmakuFilterHttp.danmakuFilter();
    SmartDialog.dismiss();
    if (result case Success(:final response)) {
      loaded = true;
      rules[0].addAll(response.rule);
      rules[1].addAll(response.rule1);
      rules[2].addAll(response.rule2);
      if (response.toast case final toast?) {
        SmartDialog.showToast(toast);
      }
    } else {
      result.toast();
    }
  }

  Future<void> removeRule(int type, int id) async {
    if (isClosed || !rules[type].any((r) => r.id == id)) return;
    final result = await DanmakuFilterHttp.danmakuFilterDel(ids: id);
    if (isClosed) return;
    if (result.isSuccess) {
      rules[type].removeWhere((r) => r.id == id);
    } else {
      result.toast();
    }
  }

  // Add first: a rejected replacement must not delete the original rule.
  Future<void> replaceRule(int type, int id, String filter) async {
    if (isClosed || !rules[type].any((r) => r.id == id)) return;
    if (rules[type].any((r) => r.filter == filter)) {
      SmartDialog.showToast(Get.context!.l10n.danmakuInputUnchanged);
      return;
    }
    final result = await DanmakuFilterHttp.danmakuFilterAdd(
      filter: filter,
      type: type,
    );
    if (isClosed) return;
    if (result case Success(:final response)) {
      if (response.id == id) {
        final i = rules[type].indexWhere((r) => r.id == id);
        if (i >= 0) rules[type][i] = response;
        return;
      }
      if (!rules[type].any((r) => r.id == response.id)) {
        rules[type].add(response);
      }
      await removeRule(type, id);
    } else {
      result.toast();
    }
  }

  Future<void> danmakuFilterDel(int tabIndex, int itemIndex, int id) async {
    SmartDialog.showLoading(
      msg: Get.context!.l10n.danmakuDeletingRule,
    );
    final res = await DanmakuFilterHttp.danmakuFilterDel(ids: id);
    SmartDialog.dismiss();
    if (res.isSuccess) {
      rules[tabIndex].removeAt(itemIndex);
      SmartDialog.showToast(Get.context!.l10n.commonDeleteSucceeded);
    } else {
      res.toast();
    }
  }

  Future<void> danmakuFilterAdd({
    required String filter,
    required int type,
  }) async {
    if (type == 2) {
      filter = getCrc32(ascii.encode(filter), 0).toRadixString(16);
    }
    SmartDialog.showLoading(
      msg: Get.context!.l10n.danmakuAddingRule,
    );
    final res = await DanmakuFilterHttp.danmakuFilterAdd(
      filter: filter,
      type: type,
    );
    SmartDialog.dismiss();
    if (res case Success(:final response)) {
      rules[type].add(response);
      SmartDialog.showToast(Get.context!.l10n.commonSucceeded);
    } else {
      res.toast();
    }
  }
}
