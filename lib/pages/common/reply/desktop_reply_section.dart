import 'package:yuri/pages/common/reply/reply_composer_visibility.dart';
import 'package:yuri/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/pages/common/reply/desktop_reply_owner.dart';
import 'package:yuri/pages/video/reply/widgets/desktop_reply_composer.dart';
import 'package:yuri/pages/video/reply/widgets/desktop_reply_thread.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// The index is only a hint. ObjectKey still compares by reply identity so
/// an insertion or re-order keeps the state of expanded threads.
class DesktopReplyKey extends ObjectKey {
  const DesktopReplyKey(ReplyInfo super.value, this.index);
  final int index;

  static int? Function(Key) lookup(
    List<ReplyInfo> replies, {
    required bool hasVote,
  }) {
    final offset = hasVote ? 1 : 0;
    // Appending a page normally leaves every existing index unchanged.
    // A reorder needs at most one pass, even with many kept-alive threads.
    late final byIdentity = Map<ReplyInfo, int>.identity()
      ..addEntries(
        replies.indexed.map((entry) => MapEntry(entry.$2, entry.$1 + offset)),
      );
    return (key) {
      if (key is! DesktopReplyKey) return null;
      final index = key.index;
      if (index >= 0 &&
          index < replies.length &&
          identical(replies[index], key.value)) {
        return index + offset;
      }
      return byIdentity[key.value];
    };
  }
}

/// Keep the draft destination and thread callbacks on the owning page. A
/// dynamic/opus subject uses its own oid and type, never the active player's.
mixin DesktopReplySection<T extends StatefulWidget>
    on State<T>, ReplyComposerVisibility<T> {
  DesktopReplyOwner get controller;
  String? get desktopVideoTag => null;
  void openDesktopReplyDetail(ReplyInfo root, int? id);

  late final _desktopFocus = FocusNode(debugLabel: 'Desktop comment');
  DesktopReplyDestination? _replyDestination;

  void _desktopReplyTo(
    ReplyInfo root,
    ReplyInfo target,
    ValueChanged<ReplyInfo?> onPublished,
  ) {
    if (root.oid.toInt() != controller.oid || controller.replyHint.$1) return;
    setState(() {
      _replyDestination = DesktopReplyDestination(
        controller: controller,
        root: root.id.toInt(),
        parent: target.id.toInt(),
        target: target,
        onPublished: onPublished,
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _desktopFocus.context == null ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      _desktopFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _desktopFocus.dispose();
    super.dispose();
  }

  Widget desktopReplyComposer({bool mobile = false, Widget? mobileActions}) =>
      scrollingReplyComposer(
        _desktopFocus,
        Obx(() {
          if (!controller.desktopSubjectReady) return const SizedBox.shrink();
          final disabled = switch (controller.loadingState.value) {
            Error(code: 12061 || 12002) => true,
            _ => controller.subjectControl?.inputDisable ?? false,
          };
          final destination = _replyDestination?.isCurrent == true
              ? _replyDestination!
              : DesktopReplyDestination(
                  controller: controller,
                  onPublished: controller.addDesktopComment,
                  mentionItem: controller.mentionItem,
                );
          final target = destination.target;
          return DesktopReplyComposer(
            mobile: mobile,
            mobileActions: mobileActions,
            key: ValueKey(controller.oid),
            focusNode: _desktopFocus,
            enabled: !disabled,
            destination: destination,
            replyTo: target == null
                ? null
                : '${context.l10n.commonReply} @${target.member.name}',
            onCancelReply: target == null
                ? null
                : () => setState(() => _replyDestination = null),
          );
        }),
      );

  Widget desktopThread(ReplyInfo root, {bool mobile = false}) {
    final owner = controller;
    final oid = owner.oid;
    int currentIndex() {
      if (owner.isClosed || owner.oid != oid) return -1;
      return owner.loadingState.value.dataOrNull?.indexWhere(
            (item) => identical(item, root),
          ) ??
          -1;
    }

    return DesktopReplyThread(
      mobile: mobile,
      root: root,
      upMid: owner.upMid,
      heroTag: desktopVideoTag,
      onOpenDetail: openDesktopReplyDetail,
      onRespond: _desktopReplyTo,
      onCommentPlusOne: owner.onCommentPlusOne,
      onCheckReply: owner.onCheckReply,
      onPublished: (reply) {
        if (owner.isClosed || owner.oid != oid) return;
        if (reply == null) {
          owner.onReload();
          return;
        }
        if (owner.enableCommAntifraud) {
          owner.onCheckReply(reply, isManual: false);
        }
        final current = owner.loadingState.value.dataOrNull
            ?.where((item) => item.id == root.id)
            .firstOrNull;
        if (current == null ||
            current.replies.any((item) => item.id == reply.id)) {
          return;
        }
        current.replies.insert(0, reply);
        current.count += 1;
        if (owner.count.value >= 0) owner.count.value++;
        owner.loadingState.refresh();
      },
      onRemove: (item) {
        final index = currentIndex();
        if (index < 0) return;
        if (item.id == root.id) {
          owner.onRemove(index, root, null);
        } else {
          root.replies.removeWhere((child) => child.id == item.id);
          if (root.count > 0) root.count -= 1;
          if (owner.count.value > 0) owner.count.value--;
          owner.loadingState.refresh();
        }
      },
      onToggleTop: (item) {
        final index = currentIndex();
        if (index >= 0) owner.onToggleTop(item, index, oid, owner.replyType);
      },
    );
  }
}
