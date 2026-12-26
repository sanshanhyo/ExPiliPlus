import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:ex_piliplus/models_new/dynamic/dyn_mention/item.dart';
import 'package:ex_piliplus/pages/video/reply/controller.dart';
import 'package:ex_piliplus/pages/video/reply/view.dart';
import 'package:ex_piliplus/pages/video/reply_reply/view.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/widget_ext.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Audio and pure-audio UGC comments have a subject, but no video player.
class StandaloneReplyController extends VideoReplyController {
  StandaloneReplyController({
    required super.heroTag,
    required this.oid,
    required this.replyType,
  });

  @override
  final int oid;

  @override
  final int replyType;

  @override
  int get sourceId => oid;

  @override
  MentionItem? get mentionItem => null;

  @override
  void replyReply(ReplyInfo replyItem, int? id) {
    VideoReplyReplyPanel.toReply(
      oid: oid,
      rootId: replyItem.id.toInt(),
      rpId: id,
      type: replyType,
    );
  }
}

class MobileMainReplyPage extends StatefulWidget {
  const MobileMainReplyPage({super.key});

  @override
  State<MobileMainReplyPage> createState() => _MobileMainReplyState();
}

class _MobileMainReplyState extends State<MobileMainReplyPage> {
  late final String _tag = 'main-reply-${identityHashCode(this)}';

  @override
  void initState() {
    super.initState();
    final args = Get.arguments as Map;
    Get.put<VideoReplyController>(
      StandaloneReplyController(
        heroTag: _tag,
        oid: args['oid'],
        replyType: args['replyType'],
      ),
      tag: _tag,
    );
  }

  @override
  void dispose() {
    Get.delete<VideoReplyController>(tag: _tag);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MobileMainReplyView(heroTag: _tag);
}

class MobileMainReplyView extends StatelessWidget {
  const MobileMainReplyView({super.key, required this.heroTag});

  final String heroTag;

  @override
  Widget build(BuildContext context) => Scaffold(
    // VideoReplyPanel handles keyboard insets and the composer's safe area.
    resizeToAvoidBottomInset: false,
    appBar: LibraryAppBar(title: Text(context.l10n.replyViewComments)),
    body: SafeArea(
      top: false,
      bottom: false,
      child: VideoReplyPanel(
        heroTag: heroTag,
        isNested: false,
      ).constraintWidth(),
    ),
  );
}
