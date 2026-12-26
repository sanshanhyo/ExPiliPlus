import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/models_new/live/live_danmaku/danmaku_msg.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/common/widgets/button/icon_button.dart';
import 'package:ex_piliplus/common/widgets/flutter/text_field/text_field.dart';
import 'package:ex_piliplus/common/widgets/view_safe_area.dart';
import 'package:ex_piliplus/http/live.dart';
import 'package:ex_piliplus/pages/common/publish/common_rich_text_pub_page.dart';
import 'package:ex_piliplus/pages/fans_medal/controller.dart';
import 'package:ex_piliplus/pages/fans_medal/medal_setting_mixin.dart';
import 'package:ex_piliplus/pages/live_emote/controller.dart';
import 'package:ex_piliplus/pages/live_emote/view.dart';
import 'package:ex_piliplus/pages/live_room/controller.dart';
import 'package:ex_piliplus/pages/live_room/medal/medal_mixin.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide TextField;

class LiveSendDmPanel extends CommonRichTextPubPage {
  final LiveRoomController liveRoomController;
  final bool inline;

  const LiveSendDmPanel({
    super.key,
    this.inline = false,
    super.items,
    super.onSave,
    super.autofocus,
    super.panelType,
    required this.liveRoomController,
  });

  @override
  State<LiveSendDmPanel> createState() => LiveSendDmState();
}

class LiveSendDmState extends CommonRichTextPubPageState<LiveSendDmPanel>
    with MedalSettingMixin, LiveMedalMixin {
  @override
  late final LiveRoomController liveController = widget.liveRoomController;
  @override
  FansMedalController get medalController => liveController.medalController;
  @override
  ColorScheme get colorScheme => theme.colorScheme;

  final _sending = false.obs;
  Worker? _emojiWorker;

  @override
  void initState() {
    super.initState();
    if (widget.inline) {
      _emojiWorker = ever(panelType, (type) {
        if (!liveController.isClosed) {
          liveController.inlineEmotesOpen.value = type == .emoji;
        }
      });
    }
  }

  void replyTo(DanmakuMsg item) {
    if (!liveController.isMainLogin) return liveController.toastNotLogin();
    if (!editController.selection.isValid) {
      editController.selection = TextSelection.collapsed(
        offset: editController.text.length,
      );
    }
    onInsertText(
      '@${item.name} ',
      .at,
      rawText: item.extra.mid.toString(),
      id: item.extra.id.toString(),
      fromClick: true,
    );
    if (panelType.value == .emoji) hidePanel();
    focusNode.requestFocus();
  }

  @override
  void dispose() {
    _emojiWorker?.dispose();
    Get.delete<LiveEmotePanelController>(
      tag: liveController.roomId.toString(),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.inline) {
      return Obx(() {
        final emoji = panelType.value == .emoji;
        return PopScope(
          canPop: !emoji,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) hidePanel();
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _inlineInput(emoji),
              Flexible(child: buildPanelContainer(Colors.transparent)),
            ],
          ),
        );
      });
    }
    return ViewSafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 640),
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            color: theme.colorScheme.surface,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              buildInputView(),
              Flexible(child: buildPanelContainer(Colors.transparent)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget? get customPanel => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(
        top: BorderSide(
          color: theme.colorScheme.outline.withValues(alpha: 0.1),
        ),
      ),
    ),
    child: LiveEmotePanel(
      onChoose: onChooseEmote,
      roomId: liveController.roomId,
      onSendEmoticonUnique: (emote) {
        onCustomPublish(
          message: emote.emoticonUnique!,
          dmType: 1,
          emoticonOptions: '[object Object]',
        );
      },
    ),
  );

  Widget _inlineInput(bool emoji) {
    final canSend = liveController.isMainLogin;
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(5, 4, 10, 6),
      child: Row(
        children: [
          Obx(
            () => IconButton(
              iconSize: 21,
              onPressed: liveController.toggleDanmaku,
              icon: Icon(
                liveController.plPlayerController.enableShowLiveDanmaku.value
                    ? CustomIcons.dm_on
                    : CustomIcons.dm_off,
              ),
            ),
          ),
          if (canSend)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 69),
              child: FittedBox(fit: BoxFit.scaleDown, child: medalBtn),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 4),
              child: GlassSurface(
                radius: 24,
                child: Row(
                  children: [
                    const SizedBox(width: 14),
                    Expanded(
                      child: RichTextField(
                        key: key,
                        readOnly: !canSend,
                        onTap: canSend ? null : liveController.toastNotLogin,
                        focusNode: focusNode,
                        controller: editController,
                        textInputAction: TextInputAction.send,
                        onSubmitted: onSubmitted,
                        onChanged: onChanged,
                        style: theme.textTheme.bodyMedium,
                        decoration: InputDecoration.collapsed(
                          hintText: context.l10n.liveDanmakuInputHint,
                          hintStyle: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: emoji
                          ? context.l10n.commonInput
                          : context.l10n.commonEmoji,
                      constraints: const BoxConstraints.tightFor(
                        width: 40,
                        height: 44,
                      ),
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        emoji
                            ? Icons.keyboard_rounded
                            : Icons.emoji_emotions_outlined,
                        size: 22,
                      ),
                      onPressed: canSend
                          ? () => updatePanelType(emoji ? .keyboard : .emoji)
                          : liveController.toastNotLogin,
                    ),
                    Obx(
                      () => IconButton(
                        tooltip: context.l10n.commonSend,
                        constraints: const BoxConstraints.tightFor(
                          width: 42,
                          height: 44,
                        ),
                        padding: EdgeInsets.zero,
                        icon: _sending.value
                            ? const GlassMotion.ring(size: 18)
                            : const Icon(
                                Icons.arrow_circle_up_rounded,
                                size: 29,
                              ),
                        color: scheme.primary,
                        onPressed:
                            canSend && !_sending.value && enablePublish.value
                            ? onPublishThrottle
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildInputView() {
    return Padding(
      padding: const .only(left: 8, top: 2, right: 8),
      child: Row(
        children: [
          Obx(
            () {
              final isEmoji = panelType.value == .emoji;
              return iconButton(
                tooltip: context.l10n.commonEmoji,
                onPressed: () => updatePanelType(isEmoji ? .keyboard : .emoji),
                iconSize: 22,
                icon: const Icon(Icons.emoji_emotions_outlined),
                iconColor: isEmoji
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              );
            },
          ),
          ?medalBtn,
          const SizedBox(width: 12),
          Expanded(
            child: RichTextField(
              key: key,
              textInputAction: .send,
              controller: editController,
              autofocus: false,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              focusNode: focusNode,
              decoration: InputDecoration(
                hintText: context.l10n.liveDanmakuInputHint,
                border: InputBorder.none,
                hintStyle: const TextStyle(fontSize: 14),
              ),
              style: theme.textTheme.bodyLarge,
              // inputFormatters: [LengthLimitingTextInputFormatter(20)],
            ),
          ),
          Obx(
            () => enablePublish.value
                ? iconButton(
                    iconSize: 22,
                    iconColor: theme.colorScheme.onSurfaceVariant,
                    onPressed: () {
                      editController.clear();
                      enablePublish.value = false;
                    },
                    icon: const Icon(Icons.clear),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(width: 12),
          Obx(
            () => iconButton(
              tooltip: context.l10n.commonSend,
              iconSize: 22,
              iconColor: enablePublish.value
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outline,
              onPressed: enablePublish.value ? onPublishThrottle : null,
              icon: const Icon(Icons.send),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Future<void> onCustomPublish({
    String? message,
    List? pictures,
    int? dmType,
    emoticonOptions,
  }) async {
    if (_sending.value) return;
    final original = editController.text;
    final customEmote = dmType == 1;
    int replyMid = 0;
    String replyDmid = '';
    if (message == null) {
      final buffer = StringBuffer();
      for (final e in editController.items) {
        if (e.type == .at) {
          replyMid = int.parse(e.rawText);
          replyDmid = e.id!;
        } else {
          buffer.write(e.rawText);
        }
      }
      message = buffer.toString();
    }
    if (message.trim().isEmpty) return;
    _sending.value = true;
    try {
      final res = await LiveHttp.sendLiveMsg(
        roomId: liveController.roomId,
        msg: message,
        dmType: dmType,
        emoticonOptions: emoticonOptions,
        replyMid: replyMid,
        replayDmid: replyDmid,
      );
      if (!mounted) return;
      if (res.isSuccess) {
        if (widget.inline) {
          if (!customEmote && editController.text == original) {
            editController.clear();
            enablePublish.value = false;
            liveController.savedDanmaku = null;
          }
          if (!liveController.disableAutoScroll.value) {
            liveController.scrollToBottom();
          }
          return;
        }
        hasPub = true;
        Get.back();
        liveController
          ..savedDanmaku?.clear()
          ..savedDanmaku = null;
        SmartDialog.showToast(context.l10n.messagesSent);
      } else {
        res.toast();
      }
    } on Exception {
      if (mounted) SmartDialog.showToast(context.l10n.networkConnectionError);
    } finally {
      if (mounted) _sending.value = false;
    }
  }

  @override
  Future<void>? onMention([bool fromClick = false]) => null;
}
