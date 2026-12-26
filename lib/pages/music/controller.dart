import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/music.dart';
import 'package:ex_piliplus/models_new/music/bgm_detail.dart';
import 'package:ex_piliplus/pages/common/dyn/common_dyn_controller.dart';
import 'package:get/get.dart';

class MusicDetailController extends CommonDynController {
  @override
  bool get inlineReplies => PlatformUtils.isMobile;

  @override
  late final int oid;
  @override
  late final int replyType;

  @override
  dynamic get sourceId => oid.toString();

  final infoState = LoadingState<MusicDetail>.loading().obs;

  late final String musicId;

  String get shareUrl =>
      'https://music.bilibili.com/h5/music-detail?music_id=$musicId';

  @override
  void onInit() {
    super.onInit();
    musicId = Get.parameters['musicId']!;
    getMusicDetail();
  }

  Future<void> getMusicDetail() async {
    infoState.value = LoadingState.loading();
    final res = await MusicHttp.bgmDetail(musicId)
        .catchError((Object _) => const Error(null));
    if (isClosed) return;
    if (res case Success(:final response)) {
      final comment = response.musicComment;
      if (comment?.oid == null || comment!.oid! <= 0) {
        infoState.value = res;
        return;
      }
      oid = comment.oid!;
      replyType = comment.pageType ?? 47;
      count.value = comment.nums ?? -1;
      markReplySubjectReady();
      queryData();
    }
    infoState.value = res;
  }
}
