import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';

import 'dart:io' show File;

import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/dialog/simple_dialog_option.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:ex_piliplus/common/widgets/view_insets_safe_area.dart';
import 'package:ex_piliplus/http/fav.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/msg.dart';
import 'package:ex_piliplus/models_new/fav/fav_folder/list.dart';
import 'package:ex_piliplus/utils/bili_utils.dart';
import 'package:ex_piliplus/utils/extension/file_ext.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

class CreateFavPage extends StatefulWidget {
  final ValueChanged<FavFolderInfo?>? onFinished;
  const CreateFavPage.inline({super.key, required this.onFinished})
    : mediaId = null,
      _useRouteParameters = false;

  const CreateFavPage({super.key})
    : mediaId = null,
      _useRouteParameters = true,
      onFinished = null;

  const CreateFavPage._panel({this.mediaId})
    : _useRouteParameters = false,
      onFinished = null;

  final String? mediaId;
  final bool _useRouteParameters;

  static Future<FavFolderInfo?>? open(
    BuildContext context, {
    String? mediaId,
  }) {
    final panel = DesktopSidePanelScope.maybeOf(context);
    if (panel != null) {
      return panel.push<FavFolderInfo>(
        (_) => CreateFavPage._panel(mediaId: mediaId),
      );
    }
    // Named routes are generated as Route<dynamic>; narrow the returned
    // value instead of asking Navigator to cast the route itself.
    return Get.toNamed<dynamic>(
      '/createFav',
      parameters: mediaId == null ? null : {'mediaId': mediaId},
    )?.then((value) => value is FavFolderInfo ? value : null);
  }

  @override
  State<CreateFavPage> createState() => _CreateFavPageState();
}

class _CreateFavPageState extends State<CreateFavPage> {
  dynamic _mediaId;
  late final TextEditingController _titleController;
  late final TextEditingController _introController;
  String? _cover;
  bool _isPublic = true;
  late final _imagePicker = ImagePicker();
  String? _errMsg;
  int? _attr;
  late ThemeData theme;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _introController = TextEditingController();
    _mediaId = widget._useRouteParameters
        ? Get.parameters['mediaId']
        : widget.mediaId;
    if (_mediaId != null) {
      _getFolderInfo();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    theme = Theme.of(context);
  }

  void _getFolderInfo() {
    _errMsg = null;
    FavHttp.favFolderInfo(mediaId: _mediaId).then((res) {
      if (!mounted) return;
      if (res case Success(:final response)) {
        _titleController.text = response.title;
        _introController.text = response.intro ?? '';
        _isPublic = BiliUtils.isPublicFav(response.attr);
        _cover = response.cover;
        _attr = response.attr;
      } else {
        _errMsg = res.toString();
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _introController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final panel = DesktopSidePanelScope.maybeOf(context);
    final l10n = context.l10n;
    return SimpleScaffold(
      appBar: AppBar(
        leading: widget.onFinished == null
            ? panel?.leading(context)
            : BackButton(onPressed: () => widget.onFinished!(null)),
        title: Text(
          _mediaId != null
              ? context.l10n.commonEdit
              : context.l10n.commonCreate,
        ),
        actions: [
          TextButton(
            onPressed: () {
              if (_titleController.text.isEmpty) {
                SmartDialog.showToast(context.l10n.favoriteNameRequired);
                return;
              }
              FavHttp.addOrEditFolder(
                isAdd: _mediaId == null,
                mediaId: _mediaId,
                title: _titleController.text,
                privacy: _isPublic ? 0 : 1,
                cover: _cover ?? '',
                intro: _introController.text,
              ).then((res) {
                if (res case Success(:final response)) {
                  SmartDialog.showToast(
                    _mediaId != null
                        ? l10n.favoriteFolderUpdated
                        : l10n.favoriteFolderCreated,
                  );
                  if (mounted) {
                    if (widget.onFinished case final done?) {
                      done(response);
                    } else if (panel == null) {
                      Get.back(result: response);
                    } else {
                      panel.back(response);
                    }
                  }
                } else {
                  res.toast();
                }
              });
            },
            child: Text(context.l10n.commonDone),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: _mediaId != null
          ? _titleController.text.isNotEmpty
                ? _buildBody()
                : _errMsg?.isNotEmpty == true
                ? scrollErrorWidget(errMsg: _errMsg, onReload: _getFolderInfo)
                : m3eLoading
          : _buildBody(),
    );
  }

  Future<void> _pickImg(BuildContext context) async {
    try {
      final pickedFile = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
        requestFullMetadata: false,
      );
      if (pickedFile != null && context.mounted) {
        String imgPath = pickedFile.path;
        if (PlatformUtils.isMobile) {
          final croppedFile = await ImageCropper.platform.cropImage(
            sourcePath: imgPath,
            uiSettings: [
              AndroidUiSettings(
                toolbarTitle: context.l10n.favoriteCrop,
                toolbarColor: theme.colorScheme.secondaryContainer,
                toolbarWidgetColor: theme.colorScheme.onSecondaryContainer,
                statusBarLight: theme.isLight,
                aspectRatioPresets: [CropAspectRatioPreset.ratio16x9],
                lockAspectRatio: true,
                hideBottomControls: true,
                initAspectRatio: CropAspectRatioPreset.ratio16x9,
              ),
              IOSUiSettings(
                title: context.l10n.favoriteCrop,
                // aspectRatioPresets: [CropAspectRatioPreset.ratio16x9],
                // aspectRatioLockEnabled: false,
                // resetAspectRatioEnabled: false,
                // aspectRatioPickerButtonHidden: true,
              ),
            ],
          );
          if (croppedFile != null) {
            File(imgPath).tryDel();
            imgPath = croppedFile.path;
          }
        }
        MsgHttp.uploadImage(
          path: imgPath,
          bucket: 'medialist',
          dir: 'cover',
        ).then((res) {
          if (context.mounted) {
            if (res case Success(:final response)) {
              _cover = response['location'];
              (context as Element).markNeedsBuild();
            } else {
              res.toast();
            }
          }
          if (PlatformUtils.isMobile) {
            File(imgPath).tryDel();
          }
        });
      }
    } catch (e) {
      SmartDialog.showToast(e.toString());
    }
  }

  final leadingStyle = const TextStyle(fontSize: 14);

  void _onEditCover(BuildContext context) {
    if (_cover?.isNotEmpty == true) {
      showGlassDialog(
        context: context,
        builder: (_) => SimpleDialog(
          clipBehavior: Clip.hardEdge,
          contentPadding: const .symmetric(vertical: 12),
          children: [
            DialogOption(
              onPressed: () {
                Get.back();
                _pickImg(context);
              },
              child: Text(
                context.l10n.favoriteReplaceCover,
                style: const TextStyle(fontSize: 14),
              ),
            ),
            DialogOption(
              onPressed: () {
                Get.back();
                _cover = null;
                (context as Element).markNeedsBuild();
              },
              child: Text(
                context.l10n.favoriteRemoveCover,
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ],
        ),
      );
    } else {
      _pickImg(context);
    }
  }

  Widget _buildBody() => ViewInsetsSafeArea(
    child: SingleChildScrollView(
      padding: .only(bottom: MediaQuery.viewPaddingOf(context).bottom + 25),
      child: Column(
        spacing: 12,
        children: [
          if (_attr == null || !BiliUtils.isDefaultFav(_attr!))
            Builder(
              builder: (context) {
                return ListTile(
                  visualDensity: .standard,
                  tileColor: theme.colorScheme.onInverseSurface,
                  onTap: () {
                    EasyThrottle.throttle(
                      'imagePicker',
                      const Duration(milliseconds: 500),
                      () => _onEditCover(context),
                    );
                  },
                  leading: Text(
                    context.l10n.favoriteCover,
                    style: leadingStyle,
                  ),
                  trailing: Row(
                    spacing: 10,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_cover?.isNotEmpty == true)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: NetworkImgLayer(
                            src: _cover,
                            height: 55,
                            width: 88,
                            borderRadius: const BorderRadius.all(
                              Radius.circular(6),
                            ),
                          ),
                        ),
                      Icon(
                        Icons.keyboard_arrow_right,
                        color: theme.colorScheme.outline,
                      ),
                    ],
                  ),
                );
              },
            ),
          ListTile(
            tileColor: theme.colorScheme.onInverseSurface,
            title: Row(
              children: [
                SizedBox(
                  width: 55,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '*',
                          style: TextStyle(
                            fontSize: 14,
                            color: theme.colorScheme.error,
                          ),
                        ),
                        TextSpan(
                          text: context.l10n.favoriteName,
                          style: const TextStyle(fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: TextField(
                    autofocus: true,
                    readOnly: _attr != null && BiliUtils.isDefaultFav(_attr!),
                    controller: _titleController,
                    style: TextStyle(
                      fontSize: 14,
                      color: _attr != null && BiliUtils.isDefaultFav(_attr!)
                          ? theme.colorScheme.outline
                          : null,
                    ),
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(20),
                    ],
                    decoration: glassInput(
                      context,
                      InputDecoration(
                        isDense: true,
                        hintText: context.l10n.favoriteName,
                        hintStyle: TextStyle(
                          fontSize: 14,
                          color: theme.colorScheme.outline,
                        ),
                        border: const OutlineInputBorder(
                          borderSide: BorderSide.none,
                          gapPadding: 0,
                        ),
                        contentPadding: const EdgeInsets.all(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_attr == null || !BiliUtils.isDefaultFav(_attr!))
            ListTile(
              tileColor: theme.colorScheme.onInverseSurface,
              title: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 55,
                    child: Text(
                      context.l10n.favoriteIntro,
                      style: TextStyle(
                        fontSize: 14,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      minLines: 6,
                      maxLines: 6,
                      controller: _introController,
                      style: const TextStyle(fontSize: 14),
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(200),
                      ],
                      decoration: glassInput(
                        context,
                        InputDecoration(
                          isDense: true,
                          hintText: context.l10n.favoriteIntroHint,
                          hintStyle: TextStyle(
                            fontSize: 14,
                            color: theme.colorScheme.outline,
                          ),
                          border: const OutlineInputBorder(
                            borderSide: BorderSide.none,
                            gapPadding: 0,
                          ),
                          contentPadding: const EdgeInsets.all(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Builder(
            builder: (context) {
              void onTap() {
                _isPublic = !_isPublic;
                (context as Element).markNeedsBuild();
              }

              return ListTile(
                onTap: onTap,
                tileColor: theme.colorScheme.onInverseSurface,
                leading: Text(
                  context.l10n.favoritePublicSetting,
                  style: leadingStyle,
                ),
                trailing: Transform.scale(
                  alignment: Alignment.centerRight,
                  scale: 0.8,
                  child: Switch(
                    value: _isPublic,
                    onChanged: (value) => onTap(),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    ),
  );
}
