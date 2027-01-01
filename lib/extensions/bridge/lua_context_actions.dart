import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:yuri/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:yuri/models/model_video.dart';
import 'package:yuri/extensions/bridge/lua_comment_hooks.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/extensions/bridge/lua_video_hooks.dart';
import 'package:yuri/utils/accounts.dart';

/// Take the snapshot only on a deliberate menu click. A menu left open while
/// switching accounts or replacing a script cannot dispatch to the new owner.
final class LuaContextAction {
  LuaContextAction._(this.name, this.invoke);
  final String name;
  final Future<void> Function() invoke;

  static Iterable<LuaContextAction> video(BaseSimpleVideoItemModel item) =>
      _actions('videoMenu', () {
        final v = luaPublicVideo(item);
        return {
          'video': {
            'title': v.title,
            'duration': v.duration,
            'views': v.views,
            'coins': v.coins,
          },
        };
      });

  static Iterable<LuaContextAction> comment(ReplyInfo reply) =>
      _actions('commentMenu', () => {'comment': luaComment(reply)});

  static Iterable<LuaContextAction> _actions(
    String hook,
    Map<String, Object?> Function() data,
  ) sync* {
    final host = LuaService.instance;
    final revision = host.revision;
    final account = Accounts.libraryRevision.value;
    bool current() =>
        revision == host.revision && account == Accounts.libraryRevision.value;
    for (final script in host.active(hook)) {
      yield LuaContextAction._(script.name, () async {
        if (!current()) return;
        final result = await host.call(
          script.id,
          hook,
          data(),
          interactive: true,
          stillCurrent: current,
        );
        if (!current() || result is! Map) return;
        final message = result['message'];
        if (message is String && message.trim().isNotEmpty) {
          final line = String.fromCharCodes(message.runes.take(160)).replaceAll(
            RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]'),
            ' ',
          );
          SmartDialog.showToast('${script.name}  $line');
        }
      });
    }
  }
}
