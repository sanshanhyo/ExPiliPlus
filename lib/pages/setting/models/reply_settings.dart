import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';

import 'dart:io' show Platform;

import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/models/common/reply/reply_sort_type.dart';
import 'package:ex_piliplus/pages/setting/models/comment_author_filter_settings.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/pages/setting/pages/ai_comment_filter.dart';
import 'package:ex_piliplus/pages/setting/widgets/slider_dialog.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:ex_piliplus/services/ojinjinnet_nano.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart' hide RefreshIndicator;

List<SettingsModel> replySettings(BuildContext context) => [
  if (OjinjinNano.isSupported) aiCommentFilterSetting(context),
  SwitchModel(
    title: context.l10n.settingsVideoComments,
    leading: Icon(MdiIcons.commentTextOutline),
    setKey: SettingBoxKey.showVideoReply,
    defaultVal: true,
  ),
  SwitchModel(
    title: context.l10n.settingsAnimeComments,
    leading: Icon(MdiIcons.commentTextOutline),
    setKey: SettingBoxKey.showBangumiReply,
    defaultVal: true,
  ),
  NormalModel(
    desktopId: 'replyLengthLimit',
    title: context.l10n.settingsCommentFoldLines,
    subtitle: context.l10n.settingsZeroLinesDoNotFold,
    leading: const Icon(Icons.compress),
    getTrailing: (theme) => Text(
      context.l10n.settingsLineCount(
        ReplyItemGrpc.replyLengthLimit?.toString() ?? '0',
      ),
      style: theme.textTheme.titleSmall,
    ),
    onTap: _showReplyLengthDialog,
  ),
  SwitchModel(
    title: context.l10n.settingsSaveComments,
    leading: Icon(Icons.message_outlined),
    setKey: SettingBoxKey.saveReply,
    defaultVal: true,
    needReboot: true,
  ),
  SwitchModel(
    title: context.l10n.settingsCommentAntifraud,
    subtitle: context.l10n.settingsCommentAntifraudDescription,
    leading: Icon(CustomIcons.shield_reply),
    setKey: SettingBoxKey.enableCommAntifraud,
    defaultVal: false,
  ),
  if (Platform.isAndroid)
    SwitchModel(
      title: context.l10n.settingsUseBilibiliCommentCheck,
      leading: Icon(
        FontAwesomeIcons.b,
        size: 22,
      ),
      setKey: SettingBoxKey.biliSendCommAntifraud,
      defaultVal: false,
    ),
  SwitchModel(
    title: context.l10n.settingsBlockShoppingComments,
    leading: const Icon(CustomIcons.shopping_bag_not_interested),
    setKey: SettingBoxKey.antiGoodsReply,
    defaultVal: false,
    onChanged: (value) => ReplyGrpc.antiGoodsReply = value,
  ),
  NormalModel(
    desktopId: 'blockReplyAtCount',
    title: context.l10n.settingsReplyAtCount,
    getSubtitle: () => _replyAtBlockSubtitle(context),
    leading: Icon(Icons.pin_outlined),
    onTap: _showReplyAtBlockDialog,
  ),
  SwitchModel(
    title: context.l10n.settingsBlockMentionOnlyReply,
    leading: Icon(Icons.alternate_email),
    setKey: SettingBoxKey.blockAtOnlyReply,
    onChanged: _onBlockAtOnlyReplyChanged,
  ),
  SwitchModel(
    title: context.l10n.settingsBlockCopiedIntroReply,
    leading: Icon(Icons.summarize),
    setKey: SettingBoxKey.filterIntro,
    defaultVal: false,
  ),
  getBanWordModel(
    context: context,
    title: context.l10n.settingsCommentKeywordFilter,
    key: SettingBoxKey.banWordForReply,
    onChanged: (value) {
      ReplyGrpc.replyRegExp = value;
      ReplyGrpc.enableFilter = value.pattern.isNotEmpty;
    },
  ),
  ...commentAuthorFilterSettings(context),
  SwitchModel(
    title: context.l10n.settingsShowReplyThreadButton,
    leading: const Icon(Icons.view_comfortable_outlined),
    setKey: SettingBoxKey.showReplyThreadButton,
    defaultVal: false,
  ),
  SwitchModel(
    title: context.l10n.settingsShowReplyLoadProgress,
    leading: const Icon(Icons.linear_scale),
    setKey: SettingBoxKey.showReplyLoadProgress,
    defaultVal: false,
  ),
  NormalModel(
    desktopId: 'foldDepth',
    title: context.l10n.settingsReplyFoldDepth,
    getSubtitle: () => context.l10n.settingsReplyFoldDepthDescription(
      Pref.foldDepth.toString(),
    ),
    leading: const Icon(Icons.compress),
    onTap: _showReplyDepthDialog,
  ),
  SwitchModel(
    title: context.l10n.settingsCommentSearchKeywords,
    subtitle: context.l10n.settingsCommentSearchKeywordsDescription,
    leading: const Icon(Icons.search_outlined),
    setKey: SettingBoxKey.enableWordRe,
    defaultVal: false,
    onChanged: (value) => ReplyItemGrpc.enableWordRe = value,
  ),
  SwitchModel(
    title: context.l10n.settingsShowCommentsByDefault,
    subtitle: context.l10n.settingsShowCommentsByDefaultDescription,
    leading: Icon(Icons.mode_comment_outlined),
    setKey: SettingBoxKey.defaultShowComment,
    defaultVal: false,
  ),
  PopupModel(
    desktopId: 'replySortType',
    title: context.l10n.settingsCommentDisplay,
    leading: const Icon(Icons.whatshot_outlined),
    value: () => Pref.replySortType,
    items: ReplySortType.values.take(2),
    onSelected: (value, setState) => GStorage.setting
        .put(SettingBoxKey.replySortType, value.index)
        .whenComplete(setState),
  ),
  PopupModel(
    desktopId: 'reply2SortType',
    title: context.l10n.settingsNestedReplyDisplay,
    leading: const Icon(Icons.subdirectory_arrow_right_outlined),
    value: () => Pref.reply2SortType,
    items: ReplySortType.values.take(2),
    onSelected: (value, setState) => GStorage.setting
        .put(SettingBoxKey.reply2SortType, value.index)
        .whenComplete(setState),
  ),
];

void _showReplyLengthDialog(BuildContext context, VoidCallback setState) {
  String replyLengthLimit = ReplyItemGrpc.replyLengthLimit.toString();
  showGlassDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.l10n.settingsCommentFoldLines),
      content: TextFormField(
        autofocus: true,
        initialValue: replyLengthLimit,
        keyboardType: TextInputType.number,
        onChanged: (value) => replyLengthLimit = value,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: glassInput(
          context,
          InputDecoration(suffixText: context.l10n.settingsLineUnit),
        ),
      ),
      actions: [
        TextButton(
          onPressed: Get.back,
          child: Text(
            context.l10n.commonCancel,
            style: TextStyle(color: ColorScheme.of(context).outline),
          ),
        ),
        TextButton(
          onPressed: () async {
            try {
              final val = int.parse(replyLengthLimit);
              Get.back();
              ReplyItemGrpc.replyLengthLimit = val == 0 ? null : val;
              await GStorage.setting.put(SettingBoxKey.replyLengthLimit, val);
              setState();
            } catch (e) {
              SmartDialog.showToast(e.toString());
            }
          },
          child: Text(context.l10n.commonConfirm),
        ),
      ],
    ),
  );
}

String _replyAtBlockSubtitle(BuildContext context) {
  final blockReplyAtCount = Pref.blockReplyAtCount;
  if (blockReplyAtCount == null) {
    return context.l10n.commonDisabled;
  }
  return context.l10n.settingsReplyAtCountDescription(
    blockReplyAtCount.toString(),
  );
}

Future<void> _showReplyAtBlockDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  void onChanged([int? value]) {
    Get.back();
    ReplyGrpc.blockReplyAtCount = value;
    GStorage.setting
        .put(SettingBoxKey.blockReplyAtCount, value)
        .whenComplete(setState);
  }

  var countStr = Pref.blockReplyAtCount?.toString();
  await showGlassDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.l10n.settingsReplyAtCountDialog),
      content: TextFormField(
        autofocus: true,
        keyboardType: .number,
        initialValue: countStr,
        onChanged: (value) => countStr = value,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      ),
      actions: [
        TextButton(
          onPressed: onChanged,
          child: Text(context.l10n.commonDisabled),
        ),
        TextButton(
          onPressed: Get.back,
          child: Text(
            context.l10n.commonCancel,
            style: TextStyle(color: ColorScheme.of(context).outline),
          ),
        ),
        TextButton(
          onPressed: () {
            try {
              final count = int.parse(countStr!);
              onChanged(count > 0 ? count : null);
            } catch (e) {
              SmartDialog.showToast(e.toString());
            }
          },
          child: Text(context.l10n.commonConfirm),
        ),
      ],
    ),
  );
}

void _onBlockAtOnlyReplyChanged(bool value) =>
    ReplyGrpc.blockAtOnlyReply = value;

Future<void> _showReplyDepthDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: Text(context.l10n.settingsReplyFoldDepth),
      min: 0,
      max: 18,
      divisions: 19,
      precise: 0,
      value: Pref.foldDepth.toDouble(),
    ),
  );
  if (res != null) {
    GStorage.setting.put(SettingBoxKey.foldDepth, res.toInt());
    setState();
  }
}
