import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/utils/extension/string_ext.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';

import 'dart:async';
import 'dart:io' show File;

import 'package:ex_piliplus/common/constants.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/http/constants.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/member/profile_type.dart';
import 'package:ex_piliplus/models/user/info.dart';
import 'package:ex_piliplus/models_new/account_myinfo/data.dart';
import 'package:ex_piliplus/pages/mine/controller.dart';
import 'package:ex_piliplus/services/account_service.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/app_sign.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/file_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:dio/dio.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  LoadingState<AccountMyInfoData> _loadingState =
      LoadingState<AccountMyInfoData>.loading();
  late final TextEditingController _textController;
  late final _imagePicker = ImagePicker();
  AccountService accountService = Get.find<AccountService>();
  late ThemeData theme;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController();
    _getInfo();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    theme = Theme.of(context);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: PlatformUtils.isMobile
          ? theme.colorScheme.surface
          : null,
      appBar: PlatformUtils.isMobile
          ? LibraryAppBar(
              title: Text(context.l10n.profileTitle),
              actions: [
                TextButton(
                  onPressed: () => Navigator.maybePop(context),
                  child: Text(context.l10n.commonDone),
                ),
              ],
            )
          : AppBar(title: Text(context.l10n.profileTitle)),
      body: _buildBody(),
    );
  }

  Future<void> _getInfo() async {
    Map<String, String> data = {
      'build': '2001100',
      'c_locale': 'zh_CN',
      'channel': 'master',
      'mobi_app': 'android_hd',
      'platform': 'android',
      's_locale': 'zh_CN',
      'statistics': Constants.statistics,
    };
    Request()
        .get(
          '${HttpString.appBaseUrl}/x/v2/account/myinfo',
          queryParameters: data,
        )
        .then((res) {
          if (mounted) {
            setState(() {
              if (res.data['code'] == 0) {
                AccountMyInfoData data = AccountMyInfoData.fromJson(
                  res.data['data'],
                );
                _loadingState = Success(data);
                accountService.face.value = data.face!;
                try {
                  UserInfoData userInfo = Pref.userInfoCache!
                    ..uname = data.name
                    ..face = data.face;
                  GStorage.userInfo.put('userInfoCache', userInfo);
                } catch (_) {}
                try {
                  Get.find<MineController>().userInfo
                    ..value.uname = data.name
                    ..value.face = data.face
                    ..refresh();
                } catch (_) {}
              } else {
                _loadingState = Error(res.data['message']);
              }
            });
          }
        });
  }

  Widget _buildBody() {
    return switch (_loadingState) {
      Loading() => m3eLoading,
      Success(:final response) => _profile(response),
      Error(:final errMsg) => scrollErrorWidget(
        errMsg: errMsg,
        onReload: _getInfo,
      ),
    };
  }

  Widget _profile(AccountMyInfoData response) {
    final mobile = PlatformUtils.isMobile;
    final colors = theme.colorScheme;
    void pickAvatar() => EasyThrottle.throttle(
      'imagePicker',
      const Duration(milliseconds: 500),
      _pickImg,
    );
    final nickname = _item(
      title: context.l10n.profileNickname,
      text: response.name,
      onTap: () {
        if (response.coins! < 6) {
          SmartDialog.showToast(context.l10n.profileInsufficientCoins);
        } else {
          _editDialog(
            type: ProfileType.uname,
            title: context.l10n.profileNickname,
            text: response.name!,
          );
        }
      },
    );
    final gender = _item(
      title: context.l10n.profileGender,
      text: _sex(response.sex!),
      onTap: () => showGlassDialog(
        context: context,
        builder: (context_) => _sexDialog(response.sex!),
      ),
    );
    final birthday = _item(
      title: context.l10n.profileBirthday,
      text: response.birthday,
      onTap: () =>
          showDatePicker(
            context: context,
            initialDate: DateTime.tryParse(response.birthday ?? ''),
            firstDate: DateTime(0001, 1, 1),
            lastDate: DateTime.now(),
          ).then((res) {
            if (res != null) {
              _update(
                type: ProfileType.birthday,
                datum: DateFormatUtils.longFormat.format(res),
              );
            }
          }),
    );
    final bio = _item(
      multiline: true,
      title: context.l10n.profileBio,
      text: response.sign,
      onTap: () => _editDialog(
        type: ProfileType.sign,
        title: context.l10n.profileBio,
        text: response.sign ?? '',
      ),
    );
    final decoration = _item(
      title: context.l10n.profileAvatarDecoration,
      onTap: () => PageUtils.inAppWebview(
        'https://www.bilibili.com/h5/mall/pendant/home',
      ),
    );
    final uid = _item(
      title: 'UID',
      needIcon: false,
      text: response.mid.toString(),
      onTap: () => Utils.copyText(response.mid.toString()),
    );
    final verification = _item(
      title: context.l10n.profileVerification,
      onTap: () => PageUtils.inAppWebview(
        'https://account.bilibili.com/official/mobile/home',
      ),
    );

    final divider = Divider(
      height: 1,
      indent: mobile ? 18 : 0,
      color: theme.dividerColor.withValues(alpha: 0.1),
    );
    Widget section(List<Widget> rows) => Material(
      clipBehavior: Clip.antiAlias,
      color: colors.surfaceContainer,
      borderRadius: BorderRadius.circular(22),
      child: Column(
        children: [
          for (final (i, row) in rows.indexed) ...[
            if (i > 0) divider,
            row,
          ],
        ],
      ),
    );
    if (mobile) {
      return SafeArea(
        top: false,
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                18,
                4,
                18,
                MediaQuery.viewPaddingOf(context).bottom + 24,
              ),
              children: [
                MobileProfileAvatar(
                  url: response.face ?? '',
                  onTap: pickAvatar,
                ),
                section([nickname, uid, gender, birthday]),
                const SizedBox(height: 18),
                section([bio]),
                const SizedBox(height: 18),
                section([decoration, verification]),
              ],
            ),
          ),
        ),
      );
    }
    final space = Divider(
      thickness: 16,
      color: theme.dividerColor.withValues(alpha: .1),
    );
    return ListView(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewPaddingOf(context).bottom + 25,
      ),
      children: [
        space,
        _item(
          title: context.l10n.profileAvatar,
          widget: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: NetworkImgLayer(
              width: 55,
              height: 55,
              type: .avatar,
              src: response.face,
            ),
          ),
          onTap: pickAvatar,
        ),
        divider,
        nickname,
        divider,
        gender,
        divider,
        birthday,
        divider,
        bio,
        space,
        decoration,
        space,
        uid,
        space,
        verification,
        space,
      ],
    );
  }

  Widget _sexDialog(int current) {
    return SimpleDialog(
      clipBehavior: Clip.hardEdge,
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        _sexDialogItem(1, current, context.l10n.profileGenderMale),
        _sexDialogItem(0, current, context.l10n.profileGenderPrivate),
        _sexDialogItem(2, current, context.l10n.profileGenderFemale),
      ],
    );
  }

  Widget _sexDialogItem(
    int sex,
    int current,
    String text,
  ) {
    return ListTile(
      dense: true,
      enabled: current != sex,
      title: Padding(
        padding: const EdgeInsets.only(left: 10),
        child: Text(
          text,
          style: const TextStyle(fontSize: 14),
        ),
      ),
      trailing: current == sex ? const Icon(size: 22, Icons.check) : null,
      onTap: () {
        Get.back();
        _update(type: ProfileType.sex, datum: sex);
      },
    );
  }

  void _editDialog({
    required ProfileType type,
    required String title,
    required String text,
  }) {
    _textController.text = text;
    final lines = type == ProfileType.uname ? 1 : 4;
    showGlassDialog(
      context: context,
      builder: (BuildContext context) {
        final theme = Theme.of(context);
        return AlertDialog(
          title: Text(context.l10n.profileEditField(title)),
          content: TextField(
            controller: _textController,
            minLines: lines,
            maxLines: lines,
            autofocus: true,
            style: const TextStyle(fontSize: 14),
            textInputAction: type == ProfileType.sign
                ? TextInputAction.newline
                : null,
            inputFormatters: [
              LengthLimitingTextInputFormatter(
                type == ProfileType.uname ? 16 : 70,
              ),
            ],
            decoration: InputDecoration(
              hintText: text,
              hintStyle: TextStyle(
                fontSize: 14,
                color: theme.colorScheme.outline,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text(
                context.l10n.commonCancel,
                style: TextStyle(color: theme.colorScheme.outline),
              ),
            ),
            TextButton(
              onPressed: () {
                if (_textController.text == text) {
                  SmartDialog.showToast(
                    context.l10n.profileSameAsCurrent(title),
                  );
                } else {
                  _update(type: type);
                }
              },
              child: Text(context.l10n.commonConfirm),
            ),
          ],
        );
      },
    ).whenComplete(_textController.clear);
  }

  Future<void> _update({
    required ProfileType type,
    dynamic datum,
  }) async {
    final l10n = context.l10n;
    final accessKey = Accounts.main.accessKey;
    if (accessKey == null || accessKey.isEmpty) {
      SmartDialog.showToast(context.l10n.profileReloginRequired);
      return;
    }
    final data = <String, String>{
      'access_key': accessKey,
      'build': '2001100',
      'c_locale': 'zh_CN',
      'channel': 'master',
      'mobi_app': 'android_hd',
      'platform': 'android',
      's_locale': 'zh_CN',
      'statistics': Constants.statistics,
      if (type == ProfileType.uname)
        'uname': _textController.text
      else if (type == ProfileType.sign)
        'user_sign': _textController.text
      else if (type == ProfileType.birthday)
        'birthday': datum
      else if (type == ProfileType.sex)
        'sex': datum.toString(),
    };
    AppSign.appSign(data);
    Request()
        .post(
          '/x/member/app/${type.name}/update',
          data: data,
          options: Options(
            contentType: Headers.formUrlEncodedContentType,
          ),
        )
        .then((res) {
          if (res.data['code'] == 0) {
            AccountMyInfoData data = _loadingState.data;
            if (type == ProfileType.uname) {
              data
                ..name = _textController.text
                ..coins = data.coins! - 6;
              try {
                UserInfoData userInfo = Pref.userInfoCache!
                  ..uname = _textController.text;
                GStorage.userInfo.put('userInfoCache', userInfo);
              } catch (_) {}
              try {
                Get.find<MineController>().userInfo
                  ..value.uname = _textController.text
                  ..refresh();
              } catch (_) {}
            } else if (type == ProfileType.sign) {
              data.sign = _textController.text;
            } else if (type == ProfileType.birthday) {
              data.birthday = datum;
            } else if (type == ProfileType.sex) {
              data.sex = datum;
            }
            SmartDialog.showToast(l10n.profileUpdateSucceeded);
            if (mounted) {
              setState(() {});
            }
            if (type == ProfileType.uname || type == ProfileType.sign) {
              Get.back();
            }
          } else {
            SmartDialog.showToast(res.data['message']);
          }
        });
  }

  String _sex(int sex) {
    return switch (sex) {
      0 => context.l10n.profileGenderPrivate,
      1 => context.l10n.profileGenderMale,
      2 => context.l10n.profileGenderFemale,
      _ => context.l10n.commonUnknown,
    };
  }

  Widget _item({
    required String title,
    Widget? widget,
    String? text,
    GestureTapCallback? onTap,
    bool needIcon = true,
    bool dense = true,
    bool multiline = false,
  }) {
    if (PlatformUtils.isMobile) {
      final bio = multiline;
      final colors = theme.colorScheme;
      final label = Text(
        title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
      );
      final value = Text(
        text ?? '',
        maxLines: bio ? null : 2,
        overflow: bio ? null : TextOverflow.ellipsis,
        textAlign: bio ? TextAlign.start : TextAlign.end,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      );
      return InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              spacing: 8,
              children: [
                if (bio)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [label, if (text?.isNotEmpty ?? false) value],
                    ),
                  )
                else ...[
                  Expanded(flex: 2, child: label),
                  Expanded(flex: 3, child: value),
                ],
                Icon(
                  needIcon ? Icons.chevron_right_rounded : Icons.copy_rounded,
                  size: needIcon ? 21 : 17,
                  color: colors.outline,
                ),
              ],
            ),
          ),
        ),
      );
    }
    return ListTile(
      onTap: onTap,
      dense: dense,
      leading: Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.normal,
        ),
      ),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (text != null)
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.normal,
                  color: theme.colorScheme.outline,
                ),
              ),
            )
          else
            ?widget,
          if (needIcon)
            Icon(
              Icons.keyboard_arrow_right,
              color: theme.colorScheme.outline,
            )
          else
            const SizedBox(width: 24),
        ],
      ),
    );
  }

  Future<void> _pickImg() async {
    final l10n = context.l10n;
    try {
      final pickedFile = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
        requestFullMetadata: false,
      );
      if (pickedFile != null && mounted) {
        String? imagePath = pickedFile.path;
        String? mimeType = (pickedFile.mimeType ?? lookupMimeType(imagePath))
            ?.split('/')
            .elementAtOrNull(1);
        if (mimeType == 'gif') {
          SmartDialog.showToast(context.l10n.profileGifNotSupported);
          return;
        }
        if (PlatformUtils.isMobile) {
          final croppedFile = await ImageCropper.platform.cropImage(
            sourcePath: imagePath,
            uiSettings: [
              AndroidUiSettings(
                toolbarTitle: context.l10n.favoriteCrop,
                toolbarColor: theme.colorScheme.secondaryContainer,
                toolbarWidgetColor: theme.colorScheme.onSecondaryContainer,
                statusBarLight: theme.isLight,
                aspectRatioPresets: const [CropAspectRatioPresetCustom()],
                lockAspectRatio: true,
                hideBottomControls: true,
                cropStyle: CropStyle.circle,
                initAspectRatio: const CropAspectRatioPresetCustom(),
              ),
              IOSUiSettings(
                title: context.l10n.favoriteCrop,
                aspectRatioPresets: const [CropAspectRatioPresetCustom()],
                cropStyle: CropStyle.circle,
                aspectRatioLockEnabled: true,
                resetAspectRatioEnabled: false,
                aspectRatioPickerButtonHidden: true,
              ),
            ],
          );
          File(imagePath).tryDel();
          imagePath = croppedFile?.path;
        }
        if (imagePath != null) {
          Request()
              .post(
                '/x/member/web/face/update',
                queryParameters: {
                  'csrf': Accounts.main.csrf,
                },
                data: FormData.fromMap({
                  'dopost': 'save',
                  'DisplayRank': 10000,
                  'face': await MultipartFile.fromFile(imagePath),
                }),
              )
              .then((res) {
                if (res.data['code'] == 0) {
                  SmartDialog.showToast(l10n.profileUpdateSucceeded);
                  Future.delayed(const Duration(milliseconds: 500), () {
                    if (mounted) {
                      _getInfo();
                    }
                  });
                } else {
                  SmartDialog.showToast(res.data['message']);
                }
                if (PlatformUtils.isMobile && imagePath != null) {
                  File(imagePath).tryDel();
                }
              });
        }
      }
    } catch (e) {
      SmartDialog.showToast(e.toString());
    }
  }
}

class CropAspectRatioPresetCustom implements CropAspectRatioPresetData {
  const CropAspectRatioPresetCustom();

  @override
  (int, int) get data => const (1, 1);

  @override
  String get name => '1x1 (customized)';
}

class MobileProfileAvatar extends StatefulWidget {
  const MobileProfileAvatar({
    super.key,
    required this.url,
    required this.onTap,
  });

  final String url;
  final VoidCallback onTap;

  @override
  State<MobileProfileAvatar> createState() => _MobileProfileAvatarState();
}

class _MobileProfileAvatarState extends State<MobileProfileAvatar> {
  Color? _tint;
  String? _source;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _refreshTint();
  }

  @override
  void didUpdateWidget(MobileProfileAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _refreshTint();
  }

  void _refreshTint() {
    final url = VisualEffects.of(context).lightweight
        ? ''
        : widget.url.http2https;
    if (_source == url) return;
    _source = url;
    _tint = null;
    if (url.isNotEmpty) unawaited(_palette(url));
  }

  Future<void> _palette(String url) async {
    try {
      final palette = await ColorScheme.fromImageProvider(
        provider: ResizeImage(CachedNetworkImageProvider(url), width: 72),
      );
      if (mounted && _source == url) setState(() => _tint = palette.primary);
    } catch (_) {
      // A missing avatar keeps the user's theme seed.
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final tint = _tint ?? colors.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          radius: .53,
          colors: [tint.withValues(alpha: .32), tint.withValues(alpha: 0)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 30),
        child: Center(
          child: Semantics(
            button: true,
            label: context.l10n.profileAvatar,
            child: GestureDetector(
              onTap: widget.onTap,
              child: Stack(
                alignment: Alignment.bottomRight,
                children: [
                  if (widget.url.isNotEmpty)
                    NetworkImgLayer(
                      src: widget.url,
                      width: 100,
                      height: 100,
                      type: .avatar,
                    )
                  else
                    const CircleAvatar(
                      radius: 50,
                      child: Icon(Icons.person_rounded, size: 46),
                    ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.primary,
                      border: Border.all(color: colors.surface, width: 2),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(
                        Icons.camera_alt_rounded,
                        size: 18,
                        color: colors.onPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
