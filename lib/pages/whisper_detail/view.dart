import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/pages/whisper_detail/widget/mobile_chat.dart';

import 'dart:async';
import 'dart:io' show File;

import 'package:ex_piliplus/common/assets.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/dialog/report.dart';
import 'package:ex_piliplus/common/widgets/flutter/chat_list_view.dart';
import 'package:ex_piliplus/common/widgets/flutter/text_field/text_field.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart'
    show platformAlwaysClampingPhysics;
import 'package:ex_piliplus/grpc/bilibili/im/type.pb.dart' show Msg;
import 'package:ex_piliplus/grpc/bilibili/im/type.pbenum.dart' show MsgType;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/msg.dart';
import 'package:ex_piliplus/models/common/image_type.dart';
import 'package:ex_piliplus/models/common/publish_panel_type.dart';
import 'package:ex_piliplus/pages/common/publish/common_rich_text_pub_page.dart';
import 'package:ex_piliplus/pages/emote/view.dart';
import 'package:ex_piliplus/pages/whisper_detail/controller.dart';
import 'package:ex_piliplus/pages/whisper_detail/widget/chat_item.dart';
import 'package:ex_piliplus/pages/whisper_link_setting/view.dart';
import 'package:ex_piliplus/utils/extension/file_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/num_ext.dart';
import 'package:ex_piliplus/utils/extension/widget_ext.dart';
import 'package:ex_piliplus/utils/feed_back.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:material_ui/material_ui.dart' hide TextField;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';

class WhisperDetailPage extends CommonRichTextPubPage {
  const WhisperDetailPage({
    super.key,
    super.autofocus = false,
    this.arguments,
  });

  final Map<String, Object?>? arguments;

  static void open(
    BuildContext context, {
    required int talkerId,
    required String name,
    required String face,
    int? mid,
    bool isLive = false,
  }) {
    final arguments = <String, Object?>{
      'talkerId': talkerId,
      'name': name,
      'face': face,
      'mid': ?mid,
      'isLive': isLive,
    };
    final panel = DesktopSidePanelScope.maybeOf(context);
    if (panel != null) {
      panel.push<void>(
        (_) => WhisperDetailPage(arguments: arguments),
        name: '/whisperPanel/conversation/$talkerId',
      );
    } else {
      Get.toNamed('/whisperDetail', arguments: arguments);
    }
  }

  @override
  State<WhisperDetailPage> createState() => _WhisperDetailPageState();
}

class _WhisperDetailPageState
    extends CommonRichTextPubPageState<WhisperDetailPage> {
  late final _whisperDetailController = Get.put(
    WhisperDetailController(arguments: widget.arguments),
    tag: Utils.makeHeroTag(
      widget.arguments?['talkerId'] ?? Get.parameters['talkerId'],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final padding = MediaQuery.viewPaddingOf(context);
    late final containerColor = ElevationOverlay.colorWithOverlay(
      theme.colorScheme.surface,
      theme.hoverColor,
      1,
    );
    final mobile = PlatformUtils.isMobile;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      extendBodyBehindAppBar: mobile,
      appBar: AppBar(
        centerTitle: mobile ? true : null,
        backgroundColor: mobile ? Colors.transparent : null,
        elevation: mobile ? 0 : null,
        scrolledUnderElevation: mobile ? 0 : null,
        flexibleSpace: mobile
            ? const GlassSurface(
                radius: 0,
                level: GlassLevel.medium,
                child: SizedBox.expand(),
              )
            : null,
        leading: mobile
            ? const BackButton()
            : DesktopSidePanelScope.maybeOf(context)?.leading(context),
        title: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_whisperDetailController.mid != null) {
              feedBack();
              Get.toNamed('/member?mid=${_whisperDetailController.mid}');
            }
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              NetworkImgLayer(
                width: 34,
                height: 34,
                type: ImageType.avatar,
                src: _whisperDetailController.face,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  _whisperDetailController.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(height: 1, fontSize: 16),
                  strutStyle: const StrutStyle(
                    leading: 0,
                    height: 1,
                    fontSize: 16,
                  ),
                ),
              ),
              if (_whisperDetailController.isLive) ...[
                const SizedBox(width: 10),
                Image.asset(
                  Assets.livingRect,
                  height: 16,
                  cacheHeight: 16.cacheSize(context),
                  filterQuality: FilterQuality.low,
                ),
              ],
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: context.l10n.commonSettings,
            onPressed: () => Get.to(
              WhisperLinkSettingPage(
                talkerUid: _whisperDetailController.talkerId,
              ),
            ),
            icon: Icon(
              size: 22,
              mobile ? Icons.more_horiz_rounded : Icons.settings,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(width: 5),
        ],
      ),
      body: Padding(
        padding: EdgeInsets.only(left: padding.left, right: padding.right),
        child: Column(
          children: [
            Expanded(
              child: Listener(
                onPointerDown: hidePanel,
                behavior: HitTestBehavior.opaque,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Obx(
                    () =>
                        _buildBody(_whisperDetailController.loadingState.value),
                  ),
                ),
              ),
            ),
            if (_whisperDetailController.mid != null) ...[
              if (mobile) _previewAttachment(),
              if (mobile)
                _mobileInput(theme)
              else
                _buildInputView(theme, containerColor),
              buildPanelContainer(containerColor),
            ] else
              SizedBox(height: padding.bottom),
          ],
        ),
      ).constraintWidth(),
    );
  }

  Widget _buildBody(LoadingState<List<Msg>?> loadingState) {
    return switch (loadingState) {
      Loading() => m3eLoading,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? ChatListView.separated(
                maxExtent: 640,
                itemCount: response.length,
                padding: EdgeInsets.fromLTRB(
                  kChatListPadding,
                  kChatListPadding +
                      (PlatformUtils.isMobile
                          ? MediaQuery.viewPaddingOf(context).top +
                                kToolbarHeight
                          : 0),
                  kChatListPadding,
                  kChatListPadding,
                ),
                physics: platformAlwaysClampingPhysics,
                controller: _whisperDetailController.scrollController,
                itemBuilder: (context, int index) {
                  if (index == response.length - 1) {
                    _whisperDetailController.onLoadMore();
                  }
                  final item = response[index];
                  final isOwner =
                      item.senderUid.toInt() ==
                      _whisperDetailController.account.mid;
                  return ChatItem(
                    item: item,
                    older: response.elementAtOrNull(index + 1),
                    newer: index > 0 ? response[index - 1] : null,
                    mobileAvatar: PlatformUtils.isMobile
                        ? GestureDetector(
                            onTap: _whisperDetailController.mid == null
                                ? null
                                : () => Get.toNamed(
                                    '/member?mid=${_whisperDetailController.mid}',
                                  ),
                            child: NetworkImgLayer(
                              width: 34,
                              height: 34,
                              type: ImageType.avatar,
                              src: _whisperDetailController.face,
                            ),
                          )
                        : null,
                    mobileAction:
                        isOwner &&
                            (item.msgStatus == 1 ||
                                _whisperDetailController.mid == null)
                        ? null
                        : () => _mobileAction(item, isOwner),
                    eInfos: _whisperDetailController.eInfos,
                    onLongPress: () => onLongPress(index, item, isOwner),
                    onSecondaryTapUp: PlatformUtils.isDesktop
                        ? (e) =>
                              _showMenu(e.globalPosition, index, item, isOwner)
                        : null,
                    isOwner: isOwner,
                  );
                },
                separatorBuilder: (context, index) => SizedBox(
                  height:
                      PlatformUtils.isMobile &&
                          sameChatGroup(response[index], response[index + 1])
                      ? 3
                      : 12,
                ),
              )
            : scrollErrorWidget(onReload: _whisperDetailController.onReload),
      Error(:final errMsg) => scrollErrorWidget(
        errMsg: errMsg,
        onReload: _whisperDetailController.onReload,
      ),
    };
  }

  void _mobileAction(Msg item, bool owner) {
    if (!owner) {
      autoWrapReportDialog(
        context,
        ReportOptions.imMsgReport,
        (type, desc, _) => _whisperDetailController.onReport(
          item,
          type,
          type == 0 ? desc! : ReportOptions.imMsgReport['']![type]!,
        ),
      );
      return;
    }
    final index = _whisperDetailController.loadingState.value.dataOrNull
        ?.indexWhere((m) => m.msgKey == item.msgKey);
    if (index == null || index < 0) return;
    _whisperDetailController.sendMsg(
      message: item.msgKey.toString(),
      onClearText: () {},
      msgType: MsgType.EN_MSG_TYPE_DRAW_BACK,
      index: index,
    );
  }

  final _sending = false.obs;

  final _attachment = Rxn<XFile>();

  Future<void> _pickMobileImage() async {
    if (_sending.value) return;
    try {
      final file = await imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
        requestFullMetadata: false,
      );
      if (file == null || !mounted) return;
      _attachment.value = file;
    } catch (error) {
      if (mounted) SmartDialog.showToast(error.toString());
    }
  }

  Widget _previewAttachment() => Obx(() {
    final file = _attachment.value;
    if (file == null) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.file(
                File(file.path),
                width: 76,
                height: 76,
                cacheWidth: 240,
                fit: BoxFit.cover,
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: IconButton.filled(
                tooltip: context.l10n.commonClear,
                iconSize: 16,
                onPressed: _sending.value
                    ? null
                    : () => _attachment.value = null,
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  });

  Future<void> _sendMobile() async {
    if (_sending.value) return;
    final draft = editController.rawText;
    final file = _attachment.value;
    if (file == null && draft.trim().isEmpty) return;
    _sending.value = true;
    try {
      if (file != null) {
        final result = await MsgHttp.uploadBfs(path: file.path, biz: 'im');
        if (!mounted) return;
        if (result case Success(:final response)) {
          await _whisperDetailController.sendMsg(
            picMsg: {
              'url': response.imageUrl,
              'height': response.imageHeight,
              'width': response.imageWidth,
              'imageType': lookupMimeType(file.path)?.split('/').last ?? 'jpg',
              'original': 1,
              'size': response.imgSize,
            },
            onClearText: () {
              if (mounted) _attachment.value = null;
              unawaited(File(file.path).tryDel());
            },
          );
        } else {
          result.toast();
        }
      } else {
        await _whisperDetailController.sendMsg(
          message: draft,
          onClearText: () {
            if (!mounted || editController.rawText != draft) return;
            editController.clear();
            enablePublish.value = false;
          },
        );
      }
    } catch (error) {
      if (mounted) SmartDialog.showToast(error.toString());
    } finally {
      _sending.value = false;
    }
  }

  Widget _mobileInput(ThemeData theme) {
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 7,
        children: [
          GlassSurface(
            radius: 24,
            child: Obx(
              () => IconButton(
                constraints: const BoxConstraints.tightFor(
                  width: 44,
                  height: 44,
                ),
                tooltip: l10n.commonImage,
                onPressed: _sending.value || _attachment.value != null
                    ? null
                    : _pickMobileImage,
                icon: const Icon(Icons.add_rounded),
              ),
            ),
          ),
          Expanded(
            child: GlassSurface(
              radius: 23,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: RichTextField(
                      key: key,
                      focusNode: focusNode,
                      controller: editController,
                      minLines: 1,
                      maxLines: 4,
                      onChanged: onChanged,
                      textInputAction: TextInputAction.newline,
                      decoration: InputDecoration(
                        filled: false,
                        hintText: l10n.messagesInputHint,
                        hintMaxLines: 1,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.fromLTRB(
                          15,
                          11,
                          0,
                          11,
                        ),
                      ),
                    ),
                  ),
                  Obx(() {
                    final emoji = panelType.value == PanelType.emoji;
                    return IconButton(
                      tooltip: l10n.commonEmoji,
                      color: colors.onSurfaceVariant,
                      onPressed: () => updatePanelType(
                        emoji ? PanelType.keyboard : PanelType.emoji,
                      ),
                      icon: Icon(
                        emoji
                            ? Icons.keyboard_rounded
                            : Icons.sentiment_satisfied_alt_rounded,
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          Obx(() {
            final busy = _sending.value;
            final active =
                (enablePublish.value || _attachment.value != null) && !busy;
            return IconButton.filled(
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
              tooltip: l10n.commonSend,
              onPressed: active ? _sendMobile : null,
              icon: busy
                  ? GlassMotion.ring(color: colors.primary)
                  : const Icon(Icons.arrow_upward_rounded),
            );
          }),
        ],
      ),
    );
  }

  void _showMenu(Offset offset, int index, Msg item, bool isOwner) {
    showGlassMenu(
      context: context,
      useRootNavigator: DesktopSidePanelScope.maybeOf(context) != null,
      position: PageUtils.menuPosition(offset),
      items: [
        if (isOwner)
          PopupMenuItem(
            height: 42,
            onTap: () => _whisperDetailController.sendMsg(
              message: '${item.msgKey}',
              onClearText: editController.clear,
              msgType: MsgType.EN_MSG_TYPE_DRAW_BACK,
              index: index,
            ),
            child: Text(
              context.l10n.messagesRecall,
              style: const TextStyle(fontSize: 14),
            ),
          )
        else
          PopupMenuItem(
            height: 42,
            onTap: () => autoWrapReportDialog(
              context,
              ReportOptions.imMsgReport,
              (reasonType, reasonDesc, banUid) =>
                  _whisperDetailController.onReport(
                    item,
                    reasonType,
                    reasonType == 0
                        ? reasonDesc!
                        : ReportOptions.imMsgReport['']![reasonType]!,
                  ),
            ),
            child: Text(
              context.l10n.commonReport,
              style: const TextStyle(fontSize: 14),
            ),
          ),
      ],
    );
  }

  void onLongPress(int index, Msg item, bool isOwner) {
    Feedback.forLongPress(context);
    showGlassDialog(
      context: context,
      builder: (context) => AlertDialog(
        clipBehavior: Clip.hardEdge,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        content: isOwner
            ? ListTile(
                onTap: () {
                  Get.back();
                  _whisperDetailController.sendMsg(
                    message: '${item.msgKey}',
                    onClearText: editController.clear,
                    msgType: MsgType.EN_MSG_TYPE_DRAW_BACK,
                    index: index,
                  );
                },
                dense: true,
                title: Text(
                  context.l10n.messagesRecall,
                  style: const TextStyle(fontSize: 14),
                ),
              )
            : ListTile(
                onTap: () {
                  Get.back();
                  autoWrapReportDialog(
                    context,
                    ReportOptions.imMsgReport,
                    (reasonType, reasonDesc, banUid) =>
                        _whisperDetailController.onReport(
                          item,
                          reasonType,
                          reasonType == 0
                              ? reasonDesc!
                              : ReportOptions.imMsgReport['']![reasonType]!,
                        ),
                  );
                },
                dense: true,
                title: Text(
                  context.l10n.commonReport,
                  style: const TextStyle(fontSize: 14),
                ),
              ),
      ),
    );
  }

  Widget _buildInputView(ThemeData theme, Color containerColor) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: containerColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          IconButton(
            onPressed: () => updatePanelType(
              panelType.value == PanelType.emoji
                  ? PanelType.keyboard
                  : PanelType.emoji,
            ),
            icon: const Icon(Icons.emoji_emotions),
            tooltip: context.l10n.commonEmoji,
          ),
          Expanded(
            child: RichTextField(
              key: key,
              focusNode: focusNode,
              controller: editController,
              minLines: 1,
              maxLines: 4,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              textInputAction: TextInputAction.newline,
              decoration: InputDecoration(
                filled: true,
                hintText: context.l10n.messagesInputHint,
                fillColor: theme.colorScheme.surface,
                border: const OutlineInputBorder(
                  borderSide: BorderSide.none,
                  borderRadius: BorderRadius.all(Radius.circular(6)),
                  gapPadding: 0,
                ),
                contentPadding: const EdgeInsets.all(10),
              ),
              // inputFormatters: [LengthLimitingTextInputFormatter(500)],
            ),
          ),
          Obx(
            () {
              final enablePublish = this.enablePublish.value;
              return IconButton(
                onPressed: () async {
                  if (enablePublish) {
                    _whisperDetailController.sendMsg(
                      message: editController.rawText,
                      onClearText: () {
                        editController.clear();
                        this.enablePublish.value = false;
                      },
                    );
                  } else {
                    try {
                      final pickedFile = await imagePicker.pickImage(
                        source: ImageSource.gallery,
                        imageQuality: 100,
                        requestFullMetadata: false,
                      );
                      if (pickedFile != null) {
                        final path = pickedFile.path;
                        SmartDialog.showLoading(
                          msg: l10n.messagesUploadingImage,
                        );
                        final result = await MsgHttp.uploadBfs(
                          path: path,
                          biz: 'im',
                        );
                        if (result case Success(:final response)) {
                          final mimeType =
                              lookupMimeType(
                                path,
                              )?.split('/').elementAtOrNull(1) ??
                              'jpg';
                          final picMsg = {
                            'url': response.imageUrl,
                            'height': response.imageHeight,
                            'width': response.imageWidth,
                            'imageType': mimeType,
                            'original': 1,
                            'size': response.imgSize,
                          };
                          SmartDialog.showLoading(
                            msg: l10n.commonSending,
                          );
                          await _whisperDetailController
                              .sendMsg(
                                picMsg: picMsg,
                                onClearText: editController.clear,
                              )
                              .whenComplete(() {
                                if (PlatformUtils.isMobile) {
                                  File(path).tryDel();
                                }
                              });
                        } else {
                          SmartDialog.dismiss();
                          result.toast();
                          return;
                        }
                      }
                    } catch (e) {
                      SmartDialog.showToast(e.toString());
                    }
                  }
                },
                icon: Icon(
                  enablePublish
                      ? Icons.send
                      : Icons.add_photo_alternate_outlined,
                ),
                tooltip: enablePublish
                    ? context.l10n.commonSend
                    : context.l10n.commonImage,
              );
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget? get customPanel => EmotePanel(onChoose: onChooseEmote);

  @override
  Future<void> onCustomPublish({List? pictures}) {
    throw UnimplementedError();
  }

  @override
  Future<void>? onMention([bool fromClick = false]) => null;

  @override
  void onSave() {}
}
