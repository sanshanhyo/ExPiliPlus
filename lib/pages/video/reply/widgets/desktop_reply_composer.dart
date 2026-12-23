import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';

import 'dart:async';
import 'dart:io' show File, Platform;

import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/flutter/text_field/controller.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models/dynamics/result.dart'
    show FilePicModel, PicModel;
import 'package:ex_piliplus/models_new/dynamic/dyn_mention/item.dart';
import 'package:ex_piliplus/pages/common/publish/common_rich_text_pub_page.dart';
import 'package:ex_piliplus/pages/common/publish/publish_route.dart';
import 'package:ex_piliplus/pages/common/reply/reply_controller.dart';
import 'package:ex_piliplus/pages/emote/view.dart';
import 'package:ex_piliplus/pages/login/controller.dart';
import 'package:ex_piliplus/pages/video/reply_new/view.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/desktop_shortcuts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/file_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Capture the destination when the sidebar builds, before a pending upload
/// or an editor overlay can outlive the currently playing episode.
class DesktopReplyDestination {
  DesktopReplyDestination({
    required this.controller,
    required this.onPublished,
    this.root = 0,
    this.parent = 0,
    this.target,
    this.mentionItem,
  }) : oid = controller.oid,
       type = controller.replyType;

  final ReplyController<Object?> controller;
  final ValueChanged<ReplyInfo?> onPublished;
  final int oid;
  final int type;
  final int root;
  final int parent;
  final ReplyInfo? target;
  final MentionItem? mentionItem;

  bool get isCurrent =>
      !controller.isClosed &&
      controller.oid == oid &&
      controller.replyType == type;
}

class DesktopReplyComposer extends CommonRichTextPubPage {
  const DesktopReplyComposer({
    super.key,
    this.destination,
    this.onSend,
    this.onOpenEditor,
    this.focusNode,
    this.replyTo,
    this.onCancelReply,
    this.enabled = true,
    this.mobile = false,
    this.mobileActions,
  }) : assert(destination != null || (onSend != null && onOpenEditor != null)),
       super(autofocus: false);

  final DesktopReplyDestination? destination;
  final Future<bool> Function(String message)? onSend;
  final VoidCallback? onOpenEditor;
  final FocusNode? focusNode;
  final String? replyTo;
  final VoidCallback? onCancelReply;
  final bool enabled;
  final bool mobile;
  final Widget? mobileActions;

  // The application handles Escape before Flutter dispatches field shortcuts.
  static KeyEventResult? handleEscape() {
    final state = FocusManager.instance.primaryFocus?.context
        ?.findAncestorStateOfType<_DesktopReplyComposerState>();
    if (state == null || !state._focus.hasFocus) return null;
    return state._escape();
  }

  @override
  State<DesktopReplyComposer> createState() => _DesktopReplyComposerState();
}

typedef _Draft = ({List<RichTextItem> items, List<PicModel> images});

class _DesktopReplyComposerState
    extends CommonRichTextPubPageState<DesktopReplyComposer> {
  static const _limit = 1000;
  final _drafts = <(int, int), _Draft>{};
  late final _profileChanges = GStorage.userInfo.watch(key: 'userInfoCache');
  bool _sending = false;
  bool _switchingAccount = false;
  bool _editing = false;
  FocusNode get _focus => widget.focusNode ?? focusNode;
  bool get _busy => _sending || _switchingAccount || _editing;
  bool get _composing {
    final range = editController.value.composing;
    return range.isValid && !range.isCollapsed;
  }

  @override
  MentionItem? get topMentionItem => widget.destination?.mentionItem;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
  }

  void _focusChanged() {
    if (mounted) setState(() {});
  }

  static (int, int) _keyFor(DesktopReplyComposer composer) => (
    composer.destination?.root ?? 0,
    composer.destination?.parent ?? 0,
  );

  @override
  void didUpdateWidget(DesktopReplyComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? focusNode).removeListener(_focusChanged);
      _focus.addListener(_focusChanged);
    }
    final oldKey = _keyFor(oldWidget);
    if (oldKey != _keyFor(widget)) {
      if (editController.items.isNotEmpty || imageList.isNotEmpty) {
        _drafts[oldKey] = (
          items: editController.items.toList(),
          images: imageList.toList(),
        );
      }
      _restore(_drafts.remove(_keyFor(widget)));
    }
  }

  void _restore(_Draft? draft) {
    editController.clear();
    imageList.clear();
    if (draft == null) return;
    imageList.addAll(draft.images);
    editController.items.addAll(draft.items);
    final text = editController.plainText;
    editController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _releaseAttachments(Iterable<PicModel> pictures) {
    if (!widget.mobile || !PlatformUtils.isMobile) return;
    for (final picture in pictures.whereType<FilePicModel>()) {
      File(picture.path).tryDel();
    }
  }

  @override
  void dispose() {
    for (final draft in _drafts.values) {
      _releaseAttachments(draft.images);
    }
    _focus.removeListener(_focusChanged);
    super.dispose();
  }

  Future<void> _switchAccount() async {
    if (_busy) return;
    _focus.unfocus();
    setState(() => _switchingAccount = true);
    try {
      await LoginPageController.switchAccountDialog(context);
    } finally {
      if (mounted) setState(() => _switchingAccount = false);
    }
  }

  KeyEventResult _escape() {
    if (_composing) return KeyEventResult.ignored;
    if (!_busy) widget.onCancelReply?.call();
    _focus.unfocus();
    return KeyEventResult.handled;
  }

  KeyEventResult _keyEvent(FocusNode node, KeyEvent event) {
    if (!_focus.hasFocus || _composing || event.synthesized) {
      return KeyEventResult.ignored;
    }
    if (DesktopShortcut.escape.matches(event)) return _escape();
    if (event.logicalKey != LogicalKeyboardKey.enter &&
        event.logicalKey != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    final mods = DesktopShortcutChord.currentModifiers(
      Platform.isMacOS,
      event: event,
    );
    if (mods != 0 && mods != DesktopShortcutChord.shiftModifier) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent && !_busy && widget.enabled) {
      if (mods == 0) {
        unawaited(_send());
      } else if (editController.rawText.characters.length < _limit) {
        onInsertText('\n', RichTextType.text);
      }
    }
    return KeyEventResult.handled;
  }

  Future<void> _pickEmote() async {
    final chosen = await showGlassDialog<String>(
      context: context,
      builder: (context) => Dialog(
        child: SizedBox(
          width: 360,
          height: 270,
          child: EmotePanel(
            onChoose: (emote, _, _) => Navigator.of(context).pop(emote.text),
          ),
        ),
      ),
    );
    if (!mounted || chosen == null) return;
    if (editController.rawText.characters.length + chosen.characters.length <=
        _limit) {
      onInsertText(chosen, RichTextType.text);
    }
    _focus.requestFocus();
  }

  @override
  Future<void> onMention([bool fromClick = false]) async {
    if (_busy || !widget.enabled || !mounted) return;
    await super.onMention(fromClick);
    if (mounted) _focus.requestFocus();
  }

  @override
  void onInsertText(
    String text,
    RichTextType type, {
    String? rawText,
    Emote? emote,
    String? id,
    bool? fromClick,
  }) {
    if (!mounted || _busy || !widget.enabled) return;
    super.onInsertText(
      text,
      type,
      rawText: rawText,
      emote: emote,
      id: id,
      fromClick: fromClick,
    );
  }

  Future<void> _openEditor() async {
    if (_busy || !widget.enabled || _composing) return;
    final dest = widget.destination;
    if (dest == null) {
      widget.onOpenEditor?.call();
      return;
    }
    if (!dest.isCurrent || dest.controller.replyHint.$1) return;
    final account = Accounts.main;
    final draft = editController.items
        .map(
          (item) => RichTextItem(
            text: item.text,
            rawText: item.isRich ? item.rawText : null,
            type: item.type,
            range: item.range,
            emote: item.emote,
            id: item.id,
          ),
        )
        .toList();
    final images = imageList.toList();
    final sentTo = _keyFor(widget);
    final hint = widget.replyTo ?? context.l10n.desktopReplyInputHint;
    _focus.unfocus();
    setState(() => _editing = true);
    try {
      final route = PublishRoute<ReplyInfo>(
        settings: RouteSettings(arguments: Get.arguments),
        pageBuilder: (context, _, _) => ReplyPage(
          oid: dest.oid,
          root: dest.root,
          parent: dest.parent,
          replyType: dest.type,
          mentionItem: dest.mentionItem,
          replyItem: dest.target,
          hint: hint,
          canSubmitDesktopDraft: () =>
              mounted && dest.isCurrent && Accounts.main == account,
          items: draft,
          pics: images,
          onDesktopDraft: (items, pics) {
            // ReplyPage saves while its subtree is being disposed.
            scheduleMicrotask(() {
              if (!mounted || !dest.isCurrent) return;
              final draft = (items: items, images: pics);
              if (_keyFor(widget) == sentTo) {
                setState(() => _restore(draft));
              } else {
                _drafts[sentTo] = draft;
              }
            });
          },
          onDesktopPublished: (reply) {
            if (mounted && dest.isCurrent && Accounts.main == account) {
              dest.onPublished(reply);
              _sent(sentTo);
            }
          },
        ),
      );
      await Navigator.of(context, rootNavigator: true).push(route);
      await route.completed;
    } finally {
      if (mounted) setState(() => _editing = false);
    }
  }

  void _sent((int, int) sentTo) {
    if (!mounted) return;
    if (_keyFor(widget) != sentTo) {
      final discarded = _drafts.remove(sentTo);
      if (discarded != null) _releaseAttachments(discarded.images);
      return;
    }
    _releaseAttachments(imageList);
    _restore(null);
    widget.onCancelReply?.call();
    _focus.unfocus();
  }

  bool get _canSend {
    final hasPictures = imageList.isNotEmpty;
    return widget.enabled &&
        !_busy &&
        !_composing &&
        (editController.rawText.trim().isNotEmpty || hasPictures) &&
        editController.rawText.characters.length <= _limit;
  }

  late Future<void> Function(List? pictures) _post;

  Future<void> _send() async {
    if (!_canSend) return;
    final destination = widget.destination;
    final sentTo = _keyFor(widget);
    final account = Accounts.main;
    if (destination != null) {
      if (!account.isLogin) {
        SmartDialog.showToast(context.l10n.accountPleaseSignIn);
        return;
      }
      if (!destination.isCurrent || destination.controller.replyHint.$1) return;
    }
    final text = editController.rawText.trim();
    final mentions = <String, int>{
      for (final item in editController.items)
        if (item.type == RichTextType.at && int.tryParse(item.id ?? '') != null)
          item.rawText: int.parse(item.id!),
    };
    final send = widget.onSend;
    _post = (pictures) async {
      if (!mounted || Accounts.main != account) return;
      final success = destination == null
          ? await send!(text)
          : await postDesktopReply(
              context,
              destination: destination,
              message: text,
              mentions: mentions,
              pictures: pictures,
            );
      if (success) _sent(sentTo);
    };
    setState(() => _sending = true);
    try {
      await super.onPublish();
    } catch (_) {
      if (mounted) SmartDialog.showToast(context.l10n.commonSaveFailed);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Future<void> onCustomPublish({List? pictures}) => _post(pictures);

  Widget _avatar(BuildContext context) => StreamBuilder(
    stream: _profileChanges,
    builder: (context, _) {
      final account = Accounts.main;
      final profile = Pref.userInfoCache;
      final avatar = account.isLogin && profile?.mid == account.mid
          ? profile?.face
          : null;
      return IconButton(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.all(2),
        tooltip: context.l10n.settingsSwitchAccount,
        onPressed: _busy ? null : _switchAccount,
        icon: avatar?.isNotEmpty == true
            ? NetworkImgLayer(src: avatar, width: 26, height: 26, type: .avatar)
            : const Icon(Icons.account_circle_outlined, size: 26),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    final expanded = _focus.hasFocus || widget.replyTo != null;
    final compact = widget.mobile && widget.mobileActions != null && !expanded;
    final enabled = widget.enabled && !_busy;
    final editor = TextFieldTapRegion(
      child: AnimatedSize(
        duration: DesktopMotion.durationOf(context, DesktopMotion.exit),
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.symmetric(
            vertical: compact ? 0 : 6,
            horizontal: 8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.replyTo case final target?)
                Row(
                  children: [
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        target,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.primary,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: l10n.commonCancel,
                      onPressed: _busy ? null : widget.onCancelReply,
                      icon: const Icon(Icons.close, size: 15),
                    ),
                  ],
                ),
              Row(
                // Keep the editable and its input connection when the
                // reply-target row is inserted above it.
                key: const ValueKey('desktop-reply-editor-row'),
                crossAxisAlignment: expanded
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                children: [
                  if (!widget.mobile) _avatar(context),
                  Expanded(
                    child: Focus(
                      canRequestFocus: false,
                      onKeyEvent: widget.mobile ? null : _keyEvent,
                      child: TextField(
                        controller: editController,
                        focusNode: _focus,
                        enabled: widget.enabled,
                        readOnly: _busy,
                        keyboardType: TextInputType.multiline,
                        textInputAction: widget.mobile
                            ? TextInputAction.newline
                            : TextInputAction.send,
                        maxLength: _limit,
                        minLines: expanded ? 2 : 1,
                        maxLines: expanded || (widget.mobile && !compact)
                            ? 4
                            : 1,
                        onSubmitted: widget.mobile ? null : (_) => _send(),
                        onTapOutside: widget.mobile
                            ? (_) => _focus.unfocus()
                            : null,
                        style: widget.mobile
                            ? theme.textTheme.bodyLarge
                            : theme.textTheme.bodyMedium,
                        textAlignVertical: TextAlignVertical.center,
                        decoration: InputDecoration(
                          isDense: true,
                          filled: false,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 9,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          hintText: l10n.desktopReplyInputHint,
                          hintMaxLines: 1,
                          counterText: '',
                        ),
                      ),
                    ),
                  ),
                  if (!widget.mobile || expanded)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: l10n.replyPostComment,
                      onPressed: enabled ? _openEditor : null,
                      icon: const Icon(Icons.open_in_full, size: 17),
                    ),
                  if (!expanded && widget.mobile && !compact) ...[
                    IconButton(
                      tooltip: l10n.commonEmoji,
                      onPressed: enabled ? _pickEmote : null,
                      icon: const Icon(Icons.emoji_emotions_outlined, size: 22),
                    ),
                    IconButton(
                      tooltip: l10n.commonImage,
                      onPressed: enabled
                          ? () => onPickImageThrottle(() {
                              if (mounted) _focus.requestFocus();
                            })
                          : null,
                      icon: const Icon(Icons.image_outlined, size: 22),
                    ),
                  ] else if (!expanded && !widget.mobile)
                    _sendButton(),
                ],
              ),
              Obx(
                () => imageList.isEmpty
                    ? const SizedBox.shrink()
                    : SizedBox(
                        height: 60,
                        child: IgnorePointer(
                          ignoring: _busy,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: imageList.length,
                            itemBuilder: (_, index) => buildImage(index, 56),
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 5),
                          ),
                        ),
                      ),
              ),
              if (expanded)
                Row(
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: l10n.commonEmoji,
                      onPressed: enabled ? _pickEmote : null,
                      icon: const Icon(
                        Icons.emoji_emotions_outlined,
                        size: 19,
                      ),
                    ),
                    if ((widget.destination?.root ?? 0) == 0)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: l10n.commonImage,
                        onPressed: enabled
                            ? () => onPickImageThrottle(() {
                                if (mounted) _focus.requestFocus();
                              })
                            : null,
                        icon: const Icon(Icons.image_outlined, size: 19),
                      ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: '@',
                      onPressed: enabled ? () => onMention(true) : null,
                      icon: const Icon(Icons.alternate_email, size: 19),
                    ),
                    Expanded(
                      child: ValueListenableBuilder(
                        valueListenable: editController,
                        builder: (_, _, _) {
                          final length =
                              editController.rawText.characters.length;
                          return Text(
                            '$length/$_limit',
                            maxLines: 1,
                            textAlign: TextAlign.end,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: length > _limit
                                  ? colors.error
                                  : colors.onSurfaceVariant,
                            ),
                          );
                        },
                      ),
                    ),
                    _sendButton(),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
    if (widget.mobile) {
      return SafeArea(
        top: false,
        minimum: widget.mobileActions == null
            ? const EdgeInsets.fromLTRB(12, 6, 12, 8)
            : const EdgeInsets.fromLTRB(12, 4, 8, 4),
        child: Row(
          children: [
            Expanded(
              child: GlassSurface(
                level: GlassLevel.medium,
                radius: 24,
                child: Material(
                  type: MaterialType.transparency,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: editor,
                  ),
                ),
              ),
            ),
            if (compact) ...[const SizedBox(width: 6), widget.mobileActions!],
          ],
        ),
      );
    }
    return AnimatedContainer(
      duration: DesktopMotion.durationOf(context, DesktopMotion.exit),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          top: BorderSide(
            color: _focus.hasFocus
                ? colors.primary.withValues(alpha: .55)
                : colors.outlineVariant,
          ),
        ),
      ),
      child: editor,
    );
  }

  Widget _sendButton() => ValueListenableBuilder(
    valueListenable: editController,
    builder: (context, _, _) => Obx(() {
      return IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: context.l10n.commonSend,
        onPressed: _canSend ? _send : null,
        icon: _sending
            ? const SizedBox.square(
                dimension: 16,
                child: GlassMotion.ring(),
              )
            : const Icon(Icons.send_outlined, size: 18),
      );
    }),
  );
}

Future<bool> postDesktopReply(
  BuildContext context, {
  required DesktopReplyDestination destination,
  required String message,
  required Map<String, int> mentions,
  List? pictures,
}) async {
  final controller = destination.controller;
  if (!destination.isCurrent || controller.replyHint.$1) return false;
  final account = Accounts.main;
  final l10n = context.l10n;
  final result = await VideoHttp.replyAdd(
    oid: destination.oid,
    type: destination.type,
    message: message,
    root: destination.root,
    parent: destination.parent,
    atNameToMid: mentions,
    pictures: pictures,
    account: account,
  );
  if (result case Success(:final response)) {
    if (destination.isCurrent && Accounts.main == account) {
      destination.onPublished(response);
    }
    SmartDialog.showToast(l10n.commonSent);
    return true;
  }
  result.toast();
  return false;
}
