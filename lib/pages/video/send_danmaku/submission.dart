import 'package:canvas_danmaku/models/danmaku_content_item.dart';
import 'package:ex_piliplus/http/danmaku.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/pages/danmaku/danmaku_model.dart';
import 'package:material_ui/material_ui.dart';

typedef VideoDanmakuStyle = ({int mode, int fontSize, Color color});

Future<LoadingState<DanmakuContentItem<DanmakuExtra>>> postVideoDanmaku({
  required int cid,
  required String bvid,
  required int progress,
  required String message,
  required VideoDanmakuStyle style,
  required String midHash,
}) async {
  final colorful = style.color == Colors.transparent;
  final result = await DanmakuHttp.shootDanmaku(
    oid: cid,
    bvid: bvid,
    progress: progress,
    msg: message,
    mode: style.mode,
    fontSize: style.fontSize,
    color: colorful ? null : style.color.toARGB32() & 0xFFFFFF,
    colorful: colorful,
  );
  return switch (result) {
    Success(:final response) => Success(
      DanmakuContentItem<DanmakuExtra>(
        message,
        color: colorful ? Colors.white : style.color,
        type: switch (style.mode) {
          5 => DanmakuItemType.top,
          4 => DanmakuItemType.bottom,
          _ => DanmakuItemType.scroll,
        },
        selfSend: true,
        isColorful: colorful,
        extra: switch (response.dmid) {
          final id? => VideoDanmaku(id: id, mid: midHash),
          null => null,
        },
      ),
    ),
    Error() => result,
    Loading() => result,
  };
}
