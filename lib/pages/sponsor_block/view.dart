import 'package:yuri/common/widgets/button/desktop_back_button.dart';
import 'package:yuri/pages/setting/desktop/desktop_settings_navigator.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/common/widgets/pair.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/sponsor_block.dart';
import 'package:yuri/models/common/sponsor_block/segment_type.dart';
import 'package:yuri/models/common/sponsor_block/skip_type.dart';
import 'package:yuri/models_new/sponsor_block/user_info.dart';
import 'package:yuri/pages/setting/slide_color_picker.dart';
import 'package:yuri/pages/sponsor_block/server_list_page.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/filtering_text.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:yuri/utils/utils.dart';
import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

class SponsorBlockPage extends StatelessWidget {
  const SponsorBlockPage({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context) =>
      _SkipSettingsPage(local: false, embedded: embedded);
}

class SmartSkipPage extends StatelessWidget {
  const SmartSkipPage({super.key});

  @override
  Widget build(BuildContext context) => const _SkipSettingsPage(local: true);
}

class _SkipSettingsPage extends StatefulWidget {
  const _SkipSettingsPage({required this.local, this.embedded = false});
  final bool embedded;

  final bool local;

  @override
  State<_SkipSettingsPage> createState() => _SkipSettingsPageState();
}

class _SkipSettingsPageState extends State<_SkipSettingsPage> {
  String get _url => widget.local
      ? 'https://github.com/wzy403/BiliSmartSkip'
      : 'https://github.com/BilibiliSponsorBlock/plugin';
  final _textController = TextEditingController();
  late double _blockLimit = widget.local
      ? Pref.smartSkipLimit
      : Pref.blockLimit;
  late final _blockSettings = widget.local
      ? Pref.smartSkipSettings
      : Pref.blockSettings;
  late final List<Color> _blockColor = widget.local
      ? Pref.smartSkipColor
      : Pref.blockColor;
  late String _userId = Pref.blockUserID;
  late bool _blockToast = widget.local ? Pref.smartSkipToast : Pref.blockToast;
  late bool _blockTrack = Pref.blockTrack;
  final _userInfo = Rxn<LoadingState<UserInfo>>();
  int _statsRequest = 0;

  final Box setting = GStorage.setting;

  @override
  void initState() {
    super.initState();
    if (!widget.local && !widget.embedded && Pref.enableSponsorBlock) {
      _getUserInfo();
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _getUserInfo() async {
    final request = ++_statsRequest;
    _userInfo.value = LoadingState.loading();
    final result = await SponsorBlock.userInfo(const [
      'viewCount',
      'minutesSaved',
      'segmentCount',
    ], userId: _userId);
    if (mounted && request == _statsRequest) _userInfo.value = result;
  }

  Widget _blockLimitItem(
    ThemeData theme,
    TextStyle titleStyle,
    TextStyle subTitleStyle,
  ) => Builder(
    builder: (context) {
      final l10n = context.l10n;
      return ListTile(
        dense: true,
        onTap: () {
          _textController.text = _blockLimit.toString();
          showGlassDialog(
            context: context,
            builder: (_) => AlertDialog(
              title: Text(l10n.sponsorBlockMinimumDuration, style: titleStyle),
              content: TextFormField(
                keyboardType: const .numberWithOptions(decimal: true),
                controller: _textController,
                autofocus: true,
                decoration: const InputDecoration(suffixText: 's'),
                inputFormatters: FilteringText.decimal,
              ),
              actions: [
                TextButton(
                  onPressed: Get.back,
                  child: Text(
                    l10n.commonCancel,
                    style: TextStyle(color: theme.colorScheme.outline),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    try {
                      final value = double.parse(_textController.text);
                      if (!value.isFinite || value < 0) return;
                      _blockLimit = value;
                      Get.back();
                      setting.put(
                        widget.local
                            ? SettingBoxKey.smartSkipLimit
                            : SettingBoxKey.blockLimit,
                        _blockLimit,
                      );
                      (context as Element).markNeedsBuild();
                    } catch (e) {
                      SmartDialog.showToast(e.toString());
                    }
                  },
                  child: Text(l10n.commonConfirm),
                ),
              ],
            ),
          );
        },
        title: Text(l10n.sponsorBlockMinimumDuration, style: titleStyle),
        subtitle: Text(
          l10n.sponsorBlockMinimumDurationDescription,
          style: subTitleStyle,
        ),
        trailing: Text(
          '${_blockLimit}s',
          style: const TextStyle(fontSize: 13),
        ),
      );
    },
  );

  Widget _aboutItem(
    BuildContext context,
    TextStyle titleStyle,
    TextStyle subTitleStyle,
  ) => ListTile(
    dense: true,
    title: Text(context.l10n.sponsorBlockAbout, style: titleStyle),
    subtitle: Text(_url, style: subTitleStyle),
    onTap: () => PageUtils.launchURL(_url),
  );

  Widget _userIdItem(
    ThemeData theme,
    TextStyle titleStyle,
    TextStyle subTitleStyle,
  ) => Builder(
    builder: (context) {
      final l10n = context.l10n;
      return ListTile(
        dense: true,
        title: Text(l10n.sponsorBlockUserId, style: titleStyle),
        subtitle: Text(_userId, style: subTitleStyle),
        onTap: () {
          final key = GlobalKey<FormFieldState<String>>();
          _textController.text = _userId;
          showGlassDialog(
            context: context,
            builder: (_) {
              return AlertDialog(
                title: Text(l10n.sponsorBlockUserId, style: titleStyle),
                content: TextFormField(
                  key: key,
                  minLines: 1,
                  maxLines: 4,
                  autofocus: true,
                  controller: _textController,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\d]+')),
                  ],
                  decoration: const InputDecoration(errorMaxLines: 2),
                  validator: (value) {
                    if ((value?.length ?? -1) < 30) {
                      return l10n.sponsorBlockUserIdValidation;
                    }
                    return null;
                  },
                ),
                actions: [
                  TextButton(
                    onPressed: () {
                      Get.back();
                      _userId = Digest(
                        List.generate(16, (_) => Utils.random.nextInt(256)),
                      ).toString();
                      setting.put(SettingBoxKey.blockUserID, _userId);
                      if (Pref.enableSponsorBlock) _getUserInfo();
                      (context as Element).markNeedsBuild();
                    },
                    child: Text(l10n.sponsorBlockRandom),
                  ),
                  TextButton(
                    onPressed: Get.back,
                    child: Text(
                      l10n.commonCancel,
                      style: TextStyle(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      if (key.currentState?.validate() == true) {
                        Get.back();
                        _userId = _textController.text;
                        setting.put(SettingBoxKey.blockUserID, _userId);
                        if (Pref.enableSponsorBlock) _getUserInfo();
                        (context as Element).markNeedsBuild();
                      }
                    },
                    child: Text(l10n.commonConfirm),
                  ),
                ],
              );
            },
          );
        },
      );
    },
  );

  Widget _blockToastItem(TextStyle titleStyle) => Builder(
    builder: (context) {
      final l10n = context.l10n;
      void update() {
        _blockToast = !_blockToast;
        setting.put(
          widget.local
              ? SettingBoxKey.smartSkipToast
              : SettingBoxKey.blockToast,
          _blockToast,
        );
        (context as Element).markNeedsBuild();
      }

      return ListTile(
        dense: true,
        onTap: update,
        title: Text(
          l10n.sponsorBlockShowSkipToast,
          style: titleStyle,
        ),
        trailing: Transform.scale(
          alignment: Alignment.centerRight,
          scale: 0.8,
          child: Switch(
            value: _blockToast,
            onChanged: (val) => update(),
          ),
        ),
      );
    },
  );

  Widget _blockTrackItem(
    TextStyle titleStyle,
    TextStyle subTitleStyle,
  ) => Builder(
    builder: (context) {
      final l10n = context.l10n;
      void update() {
        _blockTrack = !_blockTrack;
        setting.put(SettingBoxKey.blockTrack, _blockTrack);
        (context as Element).markNeedsBuild();
      }

      return ListTile(
        dense: true,
        onTap: update,
        title: Text(
          l10n.sponsorBlockTrackSkips,
          style: titleStyle,
        ),
        subtitle: Text(
          l10n.sponsorBlockTrackSkipsDescription,
          style: subTitleStyle,
        ),
        trailing: Transform.scale(
          alignment: Alignment.centerRight,
          scale: 0.8,
          child: Switch(
            value: _blockTrack,
            onChanged: (val) => update(),
          ),
        ),
      );
    },
  );

  Widget _blockUserInfo(
    ThemeData theme,
    TextStyle titleStyle,
    TextStyle subTitleStyle,
  ) => Obx(
    () {
      final l10n = context.l10n;
      return ListTile(
        dense: true,
        onTap: _getUserInfo,
        title: Text(
          l10n.sponsorBlockYourInformation,
          style: titleStyle,
        ),
        subtitle: switch (_userInfo.value) {
          Loading() || null => const SizedBox.shrink(),
          Success<UserInfo>(:final response) => Text(
            response.localizedSummary(l10n),
            style: subTitleStyle,
          ),
          Error(:final errMsg) => Text(
            errMsg ?? l10n.sponsorBlockServerError,
            style: subTitleStyle.copyWith(color: theme.colorScheme.error),
          ),
        },
      );
    },
  );

  Widget _blockServerItem(TextStyle titleStyle) {
    final l10n = context.l10n;
    return ListTile(
      dense: true,
      title: Text(l10n.sponsorBlockServerAddress, style: titleStyle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        await openLocalSettingsDetail<void>(
          context,
          l10n.sponsorBlockServerAddress,
          () => const SponsorBlockServerListPage(),
        );
        if (!mounted || !Pref.enableSponsorBlock) return;
        _getUserInfo();
      },
    );
  }

  void onSelectColor(
    BuildContext context,
    int index,
    Color color,
    Pair<SegmentType, SkipType> item,
  ) {
    final l10n = context.l10n;
    showGlassDialog(
      context: context,
      builder: (_) => AlertDialog(
        clipBehavior: Clip.hardEdge,
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        title: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text:
                    '${l10n.sponsorBlockColorPickerTitle(item.first.localizedTitle(l10n))} ',
                style: const TextStyle(fontSize: 15),
              ),
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Container(
                  height: 10,
                  width: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                  ),
                ),
                style: const TextStyle(fontSize: 13, height: 1),
              ),
            ],
          ),
        ),
        content: SlideColorPicker(
          color: color,
          showResetBtn: true,
          onChanged: (Color? color) {
            _blockColor[index] = color ?? item.first.color;
            setting.put(
              widget.local
                  ? SettingBoxKey.smartSkipColor
                  : SettingBoxKey.blockColor,
              _blockColor
                  .map((item) => item.toARGB32().toRadixString(16).substring(2))
                  .toList(),
            );
            (context as Element).markNeedsBuild();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);

    const titleStyle = TextStyle(fontSize: 15);

    final subTitleStyle = TextStyle(
      fontSize: 13,
      color: theme.colorScheme.outline,
    );

    final divider = Divider(
      height: 1,
      color: theme.colorScheme.outline.withValues(alpha: 0.1),
    );

    if (PlatformUtils.isMobile && !widget.embedded) {
      Widget group(List<Widget> items) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Material(
          color: theme.colorScheme.surfaceContainerLow,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(22),
          child: Column(
            children: [
              for (final (i, item) in items.indexed) ...[
                if (i != 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 16),
                    child: divider,
                  ),
                item,
              ],
            ],
          ),
        ),
      );
      return Scaffold(
        appBar: LibraryAppBar(
          title: Text(
            widget.local ? l10n.settingsBiliSmartSkip : l10n.sponsorBlockTitle,
          ),
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              group([
                if (widget.local)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      l10n.smartSkipDescription,
                      style: subTitleStyle,
                    ),
                  ),
                _blockLimitItem(theme, titleStyle, subTitleStyle),
                _blockToastItem(titleStyle),
                if (!widget.local) ...[
                  _blockTrackItem(titleStyle, subTitleStyle),
                  _blockUserInfo(theme, titleStyle, subTitleStyle),
                ],
              ]),
              group([
                for (final (i, item) in _blockSettings.indexed)
                  if (!widget.local || i == SegmentType.sponsor.index)
                    _buildItem(theme, i, item),
              ]),
              group([
                if (!widget.local) ...[
                  _userIdItem(theme, titleStyle, subTitleStyle),
                  _blockServerItem(titleStyle),
                ],
                _aboutItem(context, titleStyle, subTitleStyle),
              ]),
            ],
          ),
        ),
      );
    }
    final sliverDivider = SliverToBoxAdapter(child: divider);

    final dividerL = SliverToBoxAdapter(
      child: Divider(
        thickness: 16,
        color: theme.colorScheme.outline.withValues(alpha: 0.1),
      ),
    );

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: widget.embedded
          ? null
          : AppBar(
              leading: DesktopBackButton.leading(context),
              title: Text(
                widget.local
                    ? l10n.settingsBiliSmartSkip
                    : l10n.sponsorBlockTitle,
              ),
            ),
      body: CustomScrollView(
        slivers: [
          if (!widget.embedded) dividerL,
          if (widget.local)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Text(l10n.smartSkipDescription, style: subTitleStyle),
              ),
            ),
          SliverToBoxAdapter(
            child: _blockLimitItem(theme, titleStyle, subTitleStyle),
          ),
          sliverDivider,
          SliverToBoxAdapter(child: _blockToastItem(titleStyle)),
          if (!widget.local) ...[
            sliverDivider,
            SliverToBoxAdapter(
              child: _blockTrackItem(titleStyle, subTitleStyle),
            ),
            sliverDivider,
            SliverToBoxAdapter(
              child: _blockUserInfo(theme, titleStyle, subTitleStyle),
            ),
          ],
          dividerL,
          SliverList.separated(
            itemCount: widget.local ? 1 : _blockSettings.length,
            itemBuilder: (context, index) {
              final policyIndex = widget.local
                  ? SegmentType.sponsor.index
                  : index;
              return _buildItem(
                theme,
                policyIndex,
                _blockSettings[policyIndex],
              );
            },
            separatorBuilder: (context, index) => divider,
          ),
          dividerL,
          if (!widget.local) ...[
            SliverToBoxAdapter(
              child: _userIdItem(theme, titleStyle, subTitleStyle),
            ),
            sliverDivider,
            SliverToBoxAdapter(child: _blockServerItem(titleStyle)),
            dividerL,
          ],
          SliverToBoxAdapter(
            child: _aboutItem(context, titleStyle, subTitleStyle),
          ),
          dividerL,
          SliverToBoxAdapter(
            child: SizedBox(
              height: 55 + MediaQuery.viewPaddingOf(context).bottom,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItem(
    ThemeData theme,
    int index,
    Pair<SegmentType, SkipType> item,
  ) {
    return Builder(
      builder: (context) {
        final l10n = context.l10n;
        Color color = _blockColor[index];
        final isDisable = item.second == SkipType.disable;
        return ListTile(
          dense: true,
          enabled: item.second != SkipType.disable,
          onTap: () => onSelectColor(context, index, color, item),
          title: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Container(
                        height: 10,
                        width: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: color,
                        ),
                      ),
                      style: const TextStyle(fontSize: 14, height: 1),
                    ),
                    TextSpan(
                      text: ' ${item.first.localizedTitle(l10n)}',
                      style: const TextStyle(fontSize: 14, height: 1),
                    ),
                  ],
                ),
              ),
              Builder(
                builder: (btnContext) {
                  return glassPopupButton<SkipType>(
                    initialValue: item.second,
                    onSelected: (e) {
                      final updateItem = isDisable || e == SkipType.disable;
                      item.second = e;
                      setting.put(
                        widget.local
                            ? SettingBoxKey.smartSkipSettings
                            : SettingBoxKey.blockSettings,
                        _blockSettings.map((e) => e.second.index).toList(),
                      );
                      if (updateItem) {
                        (context as Element).markNeedsBuild();
                      } else {
                        (btnContext as Element).markNeedsBuild();
                      }
                    },
                    itemBuilder: (context) => SkipType.values
                        .map(
                          (item) => PopupMenuItem<SkipType>(
                            value: item,
                            child: Text(item.localizedLabel(l10n)),
                          ),
                        )
                        .toList(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text.rich(
                        style: TextStyle(
                          height: 1,
                          fontSize: 14,
                          color: isDisable
                              ? theme.colorScheme.outline.withValues(
                                  alpha: 0.7,
                                )
                              : theme.colorScheme.secondary,
                        ),
                        strutStyle: const StrutStyle(
                          height: 1,
                          leading: 0,
                          fontSize: 14,
                        ),
                        TextSpan(
                          children: [
                            TextSpan(text: item.second.localizedLabel(l10n)),
                            WidgetSpan(
                              alignment: .middle,
                              child: Icon(
                                size: 14,
                                MdiIcons.unfoldMoreHorizontal,
                                color: isDisable
                                    ? theme.colorScheme.outline.withValues(
                                        alpha: 0.7,
                                      )
                                    : theme.colorScheme.secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          subtitle: Text(
            item.first.localizedDescription(l10n),
            style: TextStyle(
              fontSize: 12,
              color: isDisable ? null : theme.colorScheme.outline,
            ),
          ),
        );
      },
    );
  }
}
