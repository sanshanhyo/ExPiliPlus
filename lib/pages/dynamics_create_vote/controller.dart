import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/http/dynamics.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/msg.dart';
import 'package:ex_piliplus/models/dynamics/vote_model.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:flutter/widgets.dart' show Text;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:get/get.dart';

class CreateVoteController extends GetxController {
  CreateVoteController(this.voteId);
  final int? voteId;

  String key = Utils.generateRandomString(6);
  final RxString title = ''.obs;
  final RxString desc = ''.obs;
  final RxInt type = 0.obs;
  final RxList<Option> options = <Option>[
    Option(optDesc: '', imgUrl: ''),
    Option(optDesc: '', imgUrl: ''),
  ].obs;
  final RxInt choiceCnt = 1.obs;
  final now = DateTime.now();
  late final end = now.copyWith(day: now.day + 90);
  late Rx<DateTime> endtime;
  final RxBool canCreate = false.obs;

  final submitting = false.obs;
  final loading = false.obs;
  final loadFailed = false.obs;
  final uploading = <Option, bool>{}.obs;

  void updateCanCreate() {
    canCreate.value =
        !loading.value &&
        uploading.isEmpty &&
        options.length >= 2 &&
        options.length <= 20 &&
        title.value.trim().isNotEmpty &&
        options.every(
          (e) =>
              e.optDesc?.trim().isNotEmpty == true &&
              (type.value == 0 || e.imgUrl?.isNotEmpty == true),
        );
  }

  void reorder(int from, int to) {
    if (from == to) return;
    final copy = options.toList();
    copy.insert(to, copy.removeAt(from));
    options.assignAll(copy);
  }

  @override
  void onInit() {
    super.onInit();
    endtime = DateTime(
      now.year,
      now.month,
      now.day + 1,
      now.hour,
      now.minute,
    ).obs;
    if (voteId != null) {
      loading.value = true;
      queryData();
    }
  }

  Future<void> queryData() async {
    loading.value = true;
    loadFailed.value = false;
    try {
      final res = await DynamicsHttp.voteInfo(voteId);
      if (isClosed) return;
      if (res case Success(:final response)) {
        key = Utils.generateRandomString(6);
        title.value = response.title ?? "";
        desc.value = response.desc ?? '';
        type.value = response.options.any((e) => e.imgUrl?.isNotEmpty == true)
            ? 1
            : 0;
        options.value = response.options;
        choiceCnt.value = response.choiceCnt ?? 1;
        if (response.endTime case final seconds?) {
          endtime.value = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
        }
        loading.value = false;
        updateCanCreate();
      } else {
        loadFailed.value = true;
        showConfirmDialog(
          context: Get.context!,
          title: Text(res.toString()),
          onConfirm: Get.back,
        );
      }
    } catch (e) {
      if (!isClosed) {
        loadFailed.value = true;
        SmartDialog.showToast(e.toString());
      }
    } finally {
      if (!isClosed) loading.value = false;
    }
  }

  void onDel(int i) {
    if (options.length <= 2) return;
    uploading.remove(options.removeAt(i));
    updateCanCreate();
    if (choiceCnt.value > options.length) {
      choiceCnt.value = options.length;
    }
  }

  Future<void> onCreate({void Function(VoteInfo)? onSaved}) async {
    if (submitting.value || !canCreate.value) return;
    final duration = endtime.value.difference(DateTime.now());
    if (duration < const Duration(minutes: 5)) {
      SmartDialog.showToast(Get.context!.l10n.voteAtLeastFiveMinutes);
      return;
    }
    submitting.value = true;
    try {
      final voteInfo = VoteInfo(
        title: title.value,
        desc: desc.value,
        type: type.value,
        duration: duration.inSeconds,
        options: options
            .map(
              (e) => Option(
                optDesc: e.optDesc,
                imgUrl: type.value == 1 ? e.imgUrl : '',
              ),
            )
            .toList(),
        onlyFansLevel: 0,
        choiceCnt: choiceCnt.value,
        votePublisher: Accounts.main.mid,
        voteId: voteId,
      );
      final res = await (voteId == null
          ? DynamicsHttp.createVote(voteInfo)
          : DynamicsHttp.updateVote(voteInfo));
      if (res case Success(:final response)) {
        if (isClosed) return;
        voteInfo.voteId = response ?? voteId;
        if (voteInfo.voteId == null) {
          SmartDialog.showToast(Get.context!.l10n.commonSaveFailed);
        } else if (onSaved != null) {
          onSaved(voteInfo);
        } else {
          Get.back(result: voteInfo);
        }
      } else {
        res.toast();
      }
    } catch (e) {
      if (!isClosed) SmartDialog.showToast(e.toString());
    } finally {
      if (!isClosed) submitting.value = false;
    }
  }

  Future<void> onUpload(Option option, String path) async {
    if (uploading.containsKey(option) || !options.contains(option)) return;
    uploading[option] = true;
    updateCanCreate();
    try {
      final res = await MsgHttp.uploadBfs(
        path: path,
        category: 'daily',
        biz: 'vote',
      );
      if (isClosed || !options.contains(option)) return;
      if (res case Success(:final response)) {
        option.imgUrl = response.imageUrl;
        options.refresh();
      } else {
        res.toast();
      }
    } finally {
      if (!isClosed) {
        uploading.remove(option);
        updateCanCreate();
      }
    }
  }
}
