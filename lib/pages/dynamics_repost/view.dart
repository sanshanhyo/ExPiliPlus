import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/pages/dynamics_create/draft_store.dart';
import 'package:ex_piliplus/pages/dynamics_create/mobile_composer.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import 'package:ex_piliplus/common/widgets/flutter/draggable_scrollable_sheet.dart';
import 'package:ex_piliplus/common/widgets/flutter/text_field/text_field.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart'
    show platformClampingPhysics;
import 'package:ex_piliplus/http/dynamics.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/pages/common/publish/common_rich_text_pub_page.dart';
import 'package:ex_piliplus/pages/dynamics_mention/controller.dart';
import 'package:ex_piliplus/pages/emote/controller.dart';
import 'package:ex_piliplus/pages/emote/view.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/request_utils.dart';
import 'package:material_ui/material_ui.dart' hide TextField;

import 'dart:async';

import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_mention/item.dart';

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class RepostPanel extends CommonRichTextPubPage {
  const RepostPanel({
    super.key,
    this.item,
    this.dynIdStr,
    this.onSuccess,
    // video
    this.rid,
    this.dynType,
    this.pic,
    this.title,
    this.uname,
    // reply
    this.replyInfo,
    // mention
    this.mentionItem,
  });

  // video
  final int? rid;
  final int? dynType;
  final String? pic;
  final String? title;
  final String? uname;

  // reply
  final ({int oid, int replyType})? replyInfo;

  // mention
  final MentionItem? mentionItem;

  final DynamicItemModel? item;
  final String? dynIdStr;
  final VoidCallback? onSuccess;

  @override
  State<RepostPanel> createState() => _RepostPanelState();
}

class _RepostPanelState extends CommonRichTextPubPageState<RepostPanel> {
  final _busy = false.obs;
  bool _closing = false;
  final _owner = Accounts.main.mid;
  late final _store = DynamicDraftStore(
    _owner,
    root: p.join(appSupportDirPath, 'repost'),
  );
  late final _draftId = const Uuid().v5(
    Namespace.url.value,
    'repost/${widget.dynType}/${widget.item?.idStr ?? widget.dynIdStr ?? widget.rid}',
  );
  Timer? _saveTimer;
  bool _restored = false;

  Future<void> _restore() async {
    if (_owner <= 0) return;
    try {
      final entries = await _store.list();
      if (!mounted ||
          Accounts.main.mid != _owner ||
          editController.text.isNotEmpty) {
        return;
      }
      for (final row in entries) {
        if (row.id != _draftId) continue;
        editController.items
          ..clear()
          ..addAll(row.decodeItems());
        final text = editController.plainText;
        editController.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
        break;
      }
    } catch (_) {
      if (mounted) SmartDialog.showToast(context.l10n.feedDraftUnavailable);
    } finally {
      if (mounted) _restored = true;
    }
  }

  void _changed() {
    if (!_restored) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), _persist);
  }

  Future<bool> _persist() async {
    if (_owner <= 0 || hasPub || !_restored) return true;
    try {
      if (editController.text.trim().isEmpty) {
        await _store.delete(_draftId);
      } else {
        await _store.save(
          DynamicDraft(
            id: _draftId,
            owner: _owner,
            data: {'items': DynamicDraft.encodeItems(editController.items)},
            images: const [],
          ),
        );
      }
      return true;
    } catch (_) {
      if (mounted) SmartDialog.showToast(context.l10n.feedDraftSaveFailed);
      return false;
    }
  }

  Future<void> _close() async {
    if (isPublishing || _closing) return;
    _closing = true;
    try {
      hidePanel();
      if (editController.text.trim().isNotEmpty) {
        final choice = await showGlassSheet<bool>(
          context: context,
          builder: (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_owner > 0)
                  ListTile(
                    title: Text(ctx.l10n.feedSaveDraft),
                    onTap: () => Navigator.pop(ctx, true),
                  ),
                ListTile(
                  title: Text(
                    ctx.l10n.feedDiscardDraft,
                    style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                  ),
                  onTap: () => Navigator.pop(ctx, false),
                ),
                ListTile(
                  title: Text(ctx.l10n.feedContinueEditing),
                  onTap: () => Navigator.pop(ctx),
                ),
              ],
            ),
          ),
        );
        if (choice == null || !mounted) return;
        if (!choice) {
          _saveTimer?.cancel();
          if (_owner > 0) await _store.delete(_draftId);
          _restored = false;
        }
      }
      if (await _persist() && mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) SmartDialog.showToast(context.l10n.feedDraftSaveFailed);
    } finally {
      _closing = false;
    }
  }

  @override
  Future<void> onPublish() async {
    if (!PlatformUtils.isMobile) return super.onPublish();
    if (_owner != Accounts.main.mid) {
      SmartDialog.showToast(context.l10n.feedDraftOwnerChanged);
      return;
    }
    _busy.value = true;
    try {
      await super.onPublish();
    } finally {
      if (mounted) _busy.value = false;
    }
  }

  late final RxBool _reply = false.obs;
  late bool _isMax = false;
  late bool _isExpanded = false;

  late final _key = GlobalKey();

  late final String? _pic;
  late final String _text;
  late final String? _uname;

  @override
  void initState() {
    super.initState();
    late final modules = widget.item?.modules;
    late final moduleDynamic = modules?.moduleDynamic;
    late final major = moduleDynamic?.major;

    _pic =
        widget.pic ??
        major?.archive?.cover ??
        major?.pgc?.cover ??
        major?.opus?.pics?.firstOrNull?.url;

    _text =
        widget.title ??
        major?.opus?.summary?.text ??
        major?.archive?.title ??
        major?.pgc?.title ??
        moduleDynamic?.desc?.text ??
        '';

    _uname = widget.uname ?? modules?.moduleAuthor?.name;
    if (PlatformUtils.isMobile) {
      editController.addListener(_changed);
      unawaited(_restore());
    }
  }

  @override
  void dispose() {
    if (PlatformUtils.isMobile) {
      editController.removeListener(_changed);
      _saveTimer?.cancel();
      if (!hasPub) unawaited(_persist());
    }
    Get
      ..delete<EmotePanelController>()
      ..delete<DynMentionController>();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    if (PlatformUtils.isMobile) {
      final labels = context.l10n;
      return Obx(
        () => MobileComposer(
          title: widget.rid != null
              ? labels.feedShareToFeed
              : labels.feedRepostFeed,
          action: widget.rid != null ? labels.feedPublish : labels.commonRepost,
          close: _close,
          publish: onPublishThrottle,
          busy: _busy.value,
          editor: [
            RichTextField(
              key: key,
              controller: editController,
              minLines: 4,
              maxLines: null,
              focusNode: focusNode,
              textInputAction: TextInputAction.newline,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontSize: 17,
                height: 1.55,
              ),
              decoration: composeDecoration(context, labels.feedRepostThoughts),
            ),
            const SizedBox(height: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: .55,
                  ),
                ),
                color: theme.colorScheme.surfaceContainerLow,
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_uname?.isNotEmpty == true)
                      Text(
                        '@$_uname',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    if (_text.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          _text,
                          maxLines: 6,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.5,
                          ),
                        ),
                      ),
                    if (_pic?.isNotEmpty == true)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: LayoutBuilder(
                          builder: (context, box) => NetworkImgLayer(
                            src: _pic,
                            width: box.maxWidth,
                            height: box.maxWidth * 9 / 16,
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          tools: [
            emojiBtn,
            atBtn,
            if (widget.replyInfo != null)
              Flexible(
                child: FittedBox(fit: BoxFit.scaleDown, child: replyBtn),
              ),
          ],
          panel: buildPanelContainer(theme.colorScheme.surface),
        ),
      );
    }
    Widget page([ScrollController? scrollController]) => Column(
      key: _isMax ? _key : null,
      mainAxisSize: _isMax ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!_isMax) const SizedBox(height: 10),
        _buildAppBar(theme),
        if (_isMax) ...[
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              controller: scrollController,
              physics: platformClampingPhysics,
              children: _buildEditPanel(),
            ),
          ),
          _buildToolbar,
          buildPanelContainer(Colors.transparent),
        ] else ...[
          ..._buildEditPanel(),
          ..._buildDismiss(),
        ],
      ],
    );

    Widget child() => _isMax
        ? DynDraggableScrollableSheet(
            snap: true,
            expand: false,
            initialChildSize: 1,
            minChildSize: 0,
            maxChildSize: 1,
            snapSizes: const [1],
            builder: (context, scrollController) => page(scrollController),
          )
        : page();

    return _isExpanded
        ? child()
        : AnimatedSize(
            alignment: Alignment.topCenter,
            curve: Curves.ease,
            duration: const Duration(milliseconds: 300),
            child: child(),
          );
  }

  List<Widget> _buildEditPanel() => [
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: _isMax
          ? _buildEditWidget(theme)
          : DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    width: 2,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
              child: _buildEditPlaceHolder(),
            ),
    ),
    const SizedBox(height: 10),
    _buildRefWidget(),
  ];

  Widget _buildRefWidget() => Card(
    margin: const EdgeInsets.symmetric(horizontal: 16),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
    ),
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          if (_pic != null) ...[
            NetworkImgLayer(
              width: 40,
              height: 40,
              src: _pic,
              borderRadius: const BorderRadius.all(
                Radius.circular(6),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_uname?.isNotEmpty == true)
                  Text(
                    '@$_uname',
                    style: TextStyle(
                      color: theme.colorScheme.primary,
                      fontSize: 13,
                    ),
                  ),
                Text(
                  _text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _buildEditPlaceHolder() => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () {
      setState(() => _isMax = true);
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) {
          focusNode.requestFocus();
          setState(() => _isExpanded = true);
        }
      });
    },
    child: SizedBox(
      width: double.infinity,
      child: Text(
        context.l10n.feedSaySomething,
        style: TextStyle(
          height: 1.75,
          fontSize: 15,
          color: theme.colorScheme.outline,
        ),
      ),
    ),
  );

  Widget _buildEditWidget(ThemeData theme) => RichTextField(
    key: key,
    controller: editController,
    minLines: 4,
    maxLines: null,
    autofocus: false,
    focusNode: focusNode,
    onSubmitted: onSubmitted,
    decoration: InputDecoration(
      hintText: context.l10n.feedSaySomething,
      hintStyle: TextStyle(color: theme.colorScheme.outline),
      border: const OutlineInputBorder(
        borderSide: BorderSide.none,
        gapPadding: 0,
      ),
      contentPadding: EdgeInsets.zero,
    ),
    // inputFormatters: [LengthLimitingTextInputFormatter(1000)],
  );

  Widget _buildAppBar(ThemeData theme) => !_isMax
      ? Row(
          children: [
            const SizedBox(width: 16),
            Text(
              widget.rid != null
                  ? context.l10n.feedShareToFeed
                  : context.l10n.feedRepostFeed,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            TextButton(
              onPressed: onPublishThrottle,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                visualDensity: VisualDensity.compact,
              ),
              child: Text(
                widget.rid != null
                    ? context.l10n.feedPublishNow
                    : context.l10n.feedRepostNow,
              ),
            ),
            const SizedBox(width: 16),
          ],
        )
      : Container(
          height: 66,
          padding: const EdgeInsets.all(16),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: 34,
                  height: 34,
                  child: IconButton(
                    tooltip: context.l10n.commonBack,
                    style: ButtonStyle(
                      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                      backgroundColor: WidgetStatePropertyAll(
                        theme.colorScheme.secondaryContainer,
                      ),
                    ),
                    onPressed: Get.back,
                    icon: Icon(
                      Icons.arrow_back_outlined,
                      size: 18,
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ),
              Center(
                child: Text(
                  widget.rid != null
                      ? context.l10n.feedShareToFeed
                      : context.l10n.feedRepostFeed,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonal(
                  onPressed: onPublishThrottle,
                  style: FilledButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(
                    widget.rid != null
                        ? context.l10n.feedPublish
                        : context.l10n.commonRepost,
                  ),
                ),
              ),
            ],
          ),
        );

  Widget get _buildToolbar => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Row(
      children: [
        emojiBtn,
        const SizedBox(width: 16),
        atBtn,
        const Spacer(),
        if (widget.replyInfo != null) replyBtn,
      ],
    ),
  );

  Widget get replyBtn {
    return Obx(() {
      final reply = _reply.value;
      final color = reply
          ? theme.colorScheme.primary
          : theme.colorScheme.outline;
      return GestureDetector(
        onTap: _reply.toggle,
        behavior: .translucent,
        child: SizedBox(
          height: 36,
          child: Row(
            spacing: 4,
            mainAxisSize: .min,
            children: [
              reply
                  ? Icon(Icons.check_box_outlined, color: color, size: 20)
                  : Icon(
                      Icons.check_box_outline_blank_outlined,
                      color: color,
                      size: 20,
                    ),
              Text(
                context.l10n.feedRepostAndComment,
                style: TextStyle(color: color, height: 1),
                strutStyle: const StrutStyle(leading: 0, height: 1),
              ),
            ],
          ),
        ),
      );
    });
  }

  List<Widget> _buildDismiss() => [
    const SizedBox(height: 10),
    Divider(
      height: 1,
      color: theme.colorScheme.outline.withValues(alpha: 0.1),
    ),
    ListTile(
      dense: true,
      onTap: Get.back,
      title: Center(
        child: Text(
          context.l10n.commonCancel,
          style: TextStyle(color: theme.colorScheme.outline),
        ),
      ),
    ),
    SizedBox(height: 10 + MediaQuery.viewPaddingOf(context).bottom),
  ];

  @override
  Widget? get customPanel => EmotePanel(onChoose: onChooseEmote);

  List<Map<String, dynamic>>? getRepostContent(DynamicItemModel item) {
    try {
      return [
        {"raw_text": "//", "type": 1, "biz_id": ""},
        {
          "raw_text": "@${item.modules.moduleAuthor!.name}",
          "type": 2,
          "biz_id": item.modules.moduleAuthor!.mid.toString(),
        },
        {"raw_text": ":", "type": 1, "biz_id": ""},
        ...item.modules.moduleDynamic!.desc!.richTextNodes!.map(
          (e) {
            int type;
            String bizId;
            switch (e.type) {
              case 'RICH_TEXT_NODE_TYPE_EMOJI':
                type = 9;
                bizId = '';
              case 'RICH_TEXT_NODE_TYPE_AT':
                type = 2;
                bizId = e.rid ?? '';
              case 'RICH_TEXT_NODE_TYPE_TEXT':
              default:
                type = 1;
                bizId = '';
            }
            return {
              "raw_text": e.origText,
              "type": type,
              "biz_id": bizId,
            };
          },
        ),
      ];
    } catch (_) {
      return null;
    }
  }

  Future<void> _replyIfNeeded() async {
    final replyInfo = widget.replyInfo;
    if (replyInfo == null || !_reply.value || editController.items.isEmpty) {
      return;
    }
    final Map<String, int> atNameToMid = {};
    for (final e in editController.items) {
      if (e.type == .at) {
        atNameToMid[e.rawText] ??= int.parse(e.id!);
      }
    }
    final message = editController.rawText;
    final res = await VideoHttp.replyAdd(
      type: replyInfo.replyType,
      oid: replyInfo.oid,
      message: message,
      atNameToMid: atNameToMid,
    );
    if (mounted && res is! Success) {
      SmartDialog.showToast(context.l10n.commonSubmitFailed(res.toString()));
    }
  }

  @override
  Future<void> onCustomPublish({List? pictures}) async {
    final l10n = context.l10n;
    if (!PlatformUtils.isMobile) SmartDialog.showLoading();
    _replyIfNeeded();
    List<Map<String, dynamic>>? richContent = getRichContent();
    final hasRichText = richContent != null;
    List<Map<String, dynamic>>? repostContent = widget.item?.orig != null
        ? getRepostContent(widget.item!)
        : null;
    if (hasRichText && repostContent != null) {
      richContent.addAll(repostContent);
    }
    final res = await DynamicsHttp.createDynamic(
      mid: Accounts.main.mid,
      dynIdStr: widget.item?.idStr ?? widget.dynIdStr,
      rid: widget.rid,
      dynType: widget.dynType,
      rawText: hasRichText ? null : editController.text,
      extraContent: richContent ?? repostContent,
    );
    if (!PlatformUtils.isMobile) SmartDialog.dismiss();
    if (res case Success(:final response)) {
      hasPub = true;
      if (PlatformUtils.isMobile && _owner > 0) {
        _saveTimer?.cancel();
        try {
          await _store.delete(_draftId);
        } catch (_) {
          if (mounted) SmartDialog.showToast(context.l10n.feedDraftSaveFailed);
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      SmartDialog.showToast(l10n.feedRepostSucceeded);
      widget.onSuccess?.call();
      final id = response?['dyn_id'];
      RequestUtils.insertCreatedDyn(id);
      RequestUtils.checkCreatedDyn(
        id: id,
        dynText: editController.rawText,
      );
    } else {
      res.toast();
    }
  }

  @override
  void onSave() {}

  @override
  MentionItem? get topMentionItem => widget.mentionItem;
}
