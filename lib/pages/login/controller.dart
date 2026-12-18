import 'dart:async';
import 'dart:io';

import 'package:ex_piliplus/common/dial_prefix.dart';
import 'package:ex_piliplus/common/widgets/button/icon_button.dart';
import 'package:ex_piliplus/common/widgets/radio_widget.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/login.dart';
import 'package:ex_piliplus/models/common/account_type.dart';
import 'package:ex_piliplus/models/login/captcha_config.dart';
import 'package:ex_piliplus/models/login/model.dart';
import 'package:ex_piliplus/pages/login/geetest/geetest_webview_dialog.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/theme_utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class LoginPageController extends GetxController
    with GetSingleTickerProviderStateMixin {
  LoginPageController({
    this.isLoginStepActive,
    this.onSignedIn,
    this.inlineQr = false,
    this.loadQr = true,
  });

  // Embedded login owns its own lifetime and must never pop its parent route.
  final bool Function()? isLoginStepActive;
  final VoidCallback? onSignedIn;
  final bool inlineQr;
  final bool loadQr;
  final submitting = false.obs;
  bool get _active => !isClosed && (isLoginStepActive?.call() ?? true);
  int _qrGeneration = 0;
  int _passwordAttempt = 0;

  void _finishLogin() {
    if (!_active) return;
    final callback = onSignedIn;
    if (callback == null) {
      Get.back();
    } else if (Accounts.main.isLogin) {
      callback();
    }
  }

  final TextEditingController telTextController = TextEditingController();
  final TextEditingController usernameTextController = TextEditingController();
  final TextEditingController passwordTextController = TextEditingController();
  final TextEditingController smsCodeTextController = TextEditingController();
  final TextEditingController cookieTextController = TextEditingController();

  late final codeInfo =
      LoadingState<({String authCode, String url})>.loading().obs;

  late final TabController tabController;

  late final CaptchaDataModel captchaData = CaptchaDataModel();
  late final RxInt qrCodeLeftTime = 180.obs;
  late final RxString statusQRCode = ''.obs;

  late var selectedCountryCodeId = Login.dialPrefix.first;
  late String captchaKey = '';
  late final RxInt smsSendCooldown = 0.obs;
  late int smsSendTimestamp = 0;

  // 定时器
  Timer? qrCodeTimer;
  Timer? smsSendCooldownTimer;

  bool _isReq = false;
  bool _isVerifyingCaptcha = false;

  @override
  void onInit() {
    super.onInit();
    tabController = TabController(length: 4, vsync: this)
      ..addListener(_handleTabChange);
  }

  @override
  void onClose() {
    tabController
      ..removeListener(_handleTabChange)
      ..dispose();
    qrCodeTimer?.cancel();
    smsSendCooldownTimer?.cancel();
    telTextController.dispose();
    usernameTextController.dispose();
    passwordTextController.dispose();
    smsCodeTextController.dispose();
    cookieTextController.dispose();
    super.onClose();
  }

  void stopQRCode() {
    _qrGeneration++;
    qrCodeTimer?.cancel();
  }

  Future<void> refreshQRCode({
    Future<LoadingState<({String authCode, String url})>> Function() request =
        LoginHttp.getHDcode,
    Future<dynamic> Function(String) poll = LoginHttp.codePoll,
  }) async {
    if (!loadQr || !_active || submitting.value) return;
    stopQRCode();
    final generation = _qrGeneration;
    codeInfo.value = LoadingState.loading();
    statusQRCode.value = '';
    qrCodeLeftTime.value = 180;
    bool current() => !isClosed && generation == _qrGeneration;
    try {
      final result = await request();
      if (!current()) return;
      codeInfo.value = result;
      if (result case Success(:final response)) {
        qrCodeTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
          final left = 180 - timer.tick;
          qrCodeLeftTime.value = left;
          if (left <= 0) {
            timer.cancel();
            statusQRCode.value = Get.context!.l10n.loginQrExpired;
            return;
          }
          bool canPoll() =>
              current() &&
              timer.isActive &&
              _active &&
              !submitting.value &&
              (inlineQr || tabController.index == 2);
          if (_isReq || !canPoll()) return;
          _isReq = true;
          final passwordAttempt = _passwordAttempt;
          try {
            final value = await poll(response.authCode);
            if (passwordAttempt != _passwordAttempt || !canPoll()) return;
            if (value['status'] == true) {
              timer.cancel();
              submitting.value = true;
              try {
                statusQRCode.value = Get.context!.l10n.loginQrSucceeded;
                await setAccount(
                  value['data'],
                  value['data']['cookie_info']['cookies'],
                );
                _finishLogin();
              } finally {
                if (!isClosed) submitting.value = false;
              }
            } else if (value['code'] == 86038) {
              timer.cancel();
              qrCodeLeftTime.value = 0;
              statusQRCode.value = Get.context!.l10n.loginQrExpired;
            } else {
              statusQRCode.value = value['msg'] ?? '';
            }
          } catch (_) {
            if (current() && !timer.isActive) {
              codeInfo.value = Error(Get.context!.l10n.loginUserInfoFailed);
            }
          } finally {
            _isReq = false;
          }
        });
      }
    } catch (_) {
      if (current()) {
        codeInfo.value = Error(Get.context!.l10n.commonResourceLoadFailed);
      }
    }
  }

  void _handleTabChange() {
    if (!loadQr) return;
    if (onSignedIn != null && !inlineQr && tabController.index != 2) {
      stopQRCode();
      return;
    }
    if (tabController.index == 2) {
      if (qrCodeTimer == null || !qrCodeTimer!.isActive) {
        refreshQRCode();
      }
    }
  }

  // 申请极验验证码
  Future<void> getCaptcha(
    String geeGt,
    String geeChallenge,
    FutureOr<void> Function() onSuccess, {
    bool canRefreshRegistration = false,
  }) async {
    if (_isVerifyingCaptcha || isClosed) return;
    _isVerifyingCaptcha = true;
    var succeeded = false;
    try {
      captchaData
        ..validate = null
        ..seccode = null
        ..geetest = null;
      LoginCaptcha session = (
        gt: geeGt,
        challenge: geeChallenge,
        token: captchaData.token,
      );
      if (Platform.isIOS && canRefreshRegistration) {
        // Only SMS verification supports a new registration from preCapture.
        final resolved = await resolveLoginCaptcha(
          session,
          isUnavailable: LoginHttp.isGeetestConfigUnavailable,
          refresh: () async {
            if (isClosed) return null;
            final res = await LoginHttp.preCapture();
            return res['status'] == true
                ? parseLoginCaptcha(res['data'])
                : null;
          },
        );
        if (isClosed) return;
        if (resolved == null) {
          SmartDialog.showToast(Get.context!.l10n.loginCaptchaUnavailable);
          return;
        }
        session = resolved;
      }

      final res = await GeetestWebviewDialog.geetest(
        session.gt,
        session.challenge,
      );
      if (res == null || isClosed) return;
      final validate = res['geetest_validate'];
      final seccode = res['geetest_seccode'];
      final challenge = res['geetest_challenge'];
      if (validate is! String ||
          validate.isEmpty ||
          seccode is! String ||
          seccode.isEmpty ||
          challenge is! String ||
          challenge.isEmpty) {
        SmartDialog.showToast(Get.context!.l10n.loginCaptchaIncomplete);
        return;
      }
      captchaData
        ..token = session.token
        ..validate = validate
        ..seccode = seccode
        ..geetest = GeetestData(challenge: challenge, gt: session.gt);
      succeeded = true;
      SmartDialog.showToast(Get.context!.l10n.loginVerificationSucceeded);
    } catch (_) {
      if (!isClosed) {
        SmartDialog.showToast(Get.context!.l10n.loginCaptchaLoadFailed);
      }
    } finally {
      _isVerifyingCaptcha = false;
    }
    if (succeeded && !isClosed) await onSuccess();
  }

  static String validateCookie(String cookie) {
    return cookie
        .split(';')
        .where((e) {
          try {
            Cookie.fromSetCookieValue(e.trim());
          } catch (_) {
            return false;
          }
          return true;
        })
        .join(';');
  }

  // cookie登录
  Future<void> loginByCookie() => _submitAlternative(_loginByCookie);

  Future<void> _submitAlternative(Future<void> Function() submit) async {
    if (!_active || submitting.value) return;
    submitting.value = true;
    try {
      await submit();
    } finally {
      if (!isClosed) submitting.value = false;
    }
  }

  Future<void> _loginByCookie() async {
    final l10n = Get.context!.l10n;
    if (cookieTextController.text.isEmpty) {
      SmartDialog.showToast(l10n.loginCookieRequired);
      return;
    }
    try {
      final result = await Request().get(
        "/x/member/web/account",
        options: Options(
          headers: {
            "cookie": validateCookie(cookieTextController.text),
          },
          extra: {'account': AnonymousAccount()},
        ),
      );
      if (!_active) return;
      if (result.data['code'] == 0) {
        try {
          await LoginAccount(
            BiliCookieJar.fromJson(
              Map.fromEntries(
                cookieTextController.text.split(';').map((item) {
                  final list = item.split('=');
                  return MapEntry(list.first, list.skip(1).join());
                }),
              ),
            ),
            null,
            null,
          ).onChange();
          if (!_active) return;
          if (!Accounts.main.isLogin) await switchAccountDialog(Get.context!);
          SmartDialog.showToast(l10n.loginSucceeded);
          _finishLogin();
        } catch (e) {
          SmartDialog.showToast(l10n.loginFailedWithError(e.toString()));
        }
      } else {
        SmartDialog.showToast(l10n.loginSessionExpired);
      }
    } catch (e) {
      SmartDialog.showToast(l10n.loginUserInfoFailed);
    }
  }

  // app端密码登录
  Future<void> loginByPassword() async {
    if (!_active || submitting.value) return;
    _passwordAttempt++;
    submitting.value = true;
    try {
      await _loginByPassword();
    } on DioException {
      if (_active) {
        SmartDialog.showToast(Get.context!.l10n.commonResourceLoadFailed);
      }
    } finally {
      if (!isClosed) submitting.value = false;
    }
  }

  Future<void> _loginByPassword() async {
    if (!_active) return;
    final l10n = Get.context!.l10n;
    String username = usernameTextController.text;
    String password = passwordTextController.text;
    if (username.isEmpty || password.isEmpty) {
      SmartDialog.showToast(l10n.loginCredentialsRequired);
      return;
    }
    // if ((passwordFormKey.currentState as FormState).validate()) {
    final webKeyRes = await LoginHttp.getWebKey();
    if (!_active) return;
    if (!webKeyRes['status']) {
      SmartDialog.showToast(webKeyRes['msg']);
      return;
    }
    String salt = webKeyRes['data']['hash'];
    String key = webKeyRes['data']['key'];
    final res = await LoginHttp.loginByPwd(
      username: username,
      password: password,
      key: key,
      salt: salt,
      geeValidate: captchaData.validate,
      geeSeccode: captchaData.seccode,
      geeChallenge: captchaData.geetest?.challenge,
      recaptchaToken: captchaData.token,
    );
    if (!_active) return;
    if (res['status']) {
      final data = res['data'];
      if (data == null) {
        SmartDialog.showToast(
          l10n.loginNoDataReturned('${res["msg"]}'),
        );
        return;
      }
      if (data['status'] == 2) {
        SmartDialog.showToast(l10n.loginPhoneVerificationRequired);
        // return;
        //{"code":0,"message":"0","ttl":1,"data":{"status":2,"message":"本次登录环境存在风险, 需使用手机号进行验证或绑定","url":"https://passport.bilibili.com/h5-app/passport/risk/verify?tmp_token=9e785433940891dfa78f033fb7928181&request_id=e5a6d6480df04097870be56c6e60f7ef&source=risk","token_info":null,"cookie_info":null,"sso":null,"is_new":false,"is_tourist":false}}
        String url = data['url']!;
        Uri currentUri = Uri.parse(url);
        final safeCenterRes = await LoginHttp.safeCenterGetInfo(
          tmpCode: currentUri.queryParameters['tmp_token']!,
        );
        //{"code":0,"message":"0","ttl":1,"data":{"account_info":{"hide_tel":"111*****111","hide_mail":"aaa*****aaaa.aaa","bind_mail":true,"bind_tel":true,"tel_verify":true,"mail_verify":true,"unneeded_check":false,"bind_safe_question":false,"mid":1111111},"member_info":{"nickname":"xxxxxxx","face":"https://i0.hdslb.com/bfs/face/xxxxxxx.jpg","realname_status":false},"sns_info":{"bind_google":false,"bind_fb":false,"bind_apple":false,"bind_qq":true,"bind_weibo":true,"bind_wechat":false},"account_safe":{"score":80}}}
        if (!_active) return;
        if (!safeCenterRes['status']) {
          SmartDialog.showToast(
            l10n.loginTryAnotherMethod(
              '(${safeCenterRes['code']}) ${safeCenterRes['msg']}',
            ),
          );
          return;
        }
        Map<String, String> accountInfo = {
          "hindTel": safeCenterRes['data']['account_info']!["hide_tel"],
          "hindMail": safeCenterRes['data']['account_info']!["hide_mail"],
        };
        if (!safeCenterRes['data']['account_info']!['tel_verify']) {
          SmartDialog.showToast(l10n.loginPhoneVerificationUnavailable);
          return;
        }

        TextEditingController textFieldController = TextEditingController();
        String captchaKey = '';
        var verifying = false;
        final confirmed = await showDialog<Map>(
          context: Get.context!,
          builder: (context) => AlertDialog(
            titlePadding: const .only(left: 16, top: 18, right: 16, bottom: 12),
            contentPadding: const .symmetric(horizontal: 16),
            actionsPadding: const .symmetric(horizontal: 16, vertical: 12),
            title: Text(
              Get.context!.l10n.loginPhoneVerificationRequired,
              textAlign: .center,
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  accountInfo['hindTel'] ?? l10n.loginPhoneUnavailable,
                  style: const TextStyle(fontSize: 18),
                ),
                // 带有清空按钮的输入框
                TextField(
                  style: const TextStyle(fontSize: 15),
                  controller: textFieldController,
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    hintText: l10n.loginEnterVerificationCode,
                    hintStyle: const TextStyle(fontSize: 15),
                    suffixIcon: iconButton(
                      icon: const Icon(Icons.clear),
                      size: 32,
                      onPressed: textFieldController.clear,
                    ),
                    suffixIconConstraints: const BoxConstraints(
                      maxHeight: 32,
                      maxWidth: 32,
                    ),
                  ),
                ),
              ],
            ),
            actions: <Widget>[
              TextButton(
                child: Text(l10n.loginSendVerificationCode),
                onPressed: () async {
                  final preCaptureRes = await LoginHttp.preCapture();
                  if (!preCaptureRes['status'] ||
                      preCaptureRes['data'] == null) {
                    SmartDialog.showToast(
                      l10n.loginTryAnotherMethod(
                        '(${preCaptureRes['code']}) ${preCaptureRes['msg']} '
                        '${preCaptureRes['data']}',
                      ),
                    );
                    return;
                  }
                  String geeGt = preCaptureRes['data']['gee_gt'];
                  String geeChallenge = preCaptureRes['data']['gee_challenge'];
                  captchaData.token = preCaptureRes['data']['recaptcha_token'];
                  if (!isGeeArgumentValid(geeGt, geeChallenge)) {
                    SmartDialog.showToast(
                      l10n.loginTryAnotherMethod(
                        '(${preCaptureRes['code']}) ${preCaptureRes['msg']} '
                        '${preCaptureRes['data']}',
                      ),
                    );
                    return;
                  }

                  getCaptcha(
                    geeGt,
                    geeChallenge,
                    () async {
                      final safeCenterSendSmsCodeRes =
                          await LoginHttp.safeCenterSmsCode(
                            tmpCode: currentUri.queryParameters['tmp_token']!,
                            geeChallenge: captchaData.geetest?.challenge,
                            geeSeccode: captchaData.seccode,
                            geeValidate: captchaData.validate,
                            recaptchaToken: captchaData.token,
                            refererUrl: url,
                          );
                      if (!safeCenterSendSmsCodeRes['status']) {
                        SmartDialog.showToast(
                          l10n.loginTryAnotherMethod(
                            '(${safeCenterSendSmsCodeRes['code']}) '
                            '${safeCenterSendSmsCodeRes['msg']}',
                          ),
                        );
                        return;
                      }
                      SmartDialog.showToast(
                        l10n.loginVerificationCodeSent,
                      );
                      captchaKey =
                          safeCenterSendSmsCodeRes['data']['captcha_key'];
                    },
                    canRefreshRegistration: true,
                  );
                },
              ),
              TextButton(
                onPressed: Get.back,
                child: Text(
                  l10n.commonCancel,
                  style: TextStyle(color: ThemeUtils.theme.colorScheme.outline),
                ),
              ),
              TextButton(
                onPressed: () async {
                  if (verifying) return;
                  verifying = true;
                  try {
                    String? code = textFieldController.text;
                    if (code.isEmpty) {
                      SmartDialog.showToast(
                        l10n.loginEnterVerificationCode,
                      );
                      return;
                    }
                    final safeCenterSmsVerifyRes =
                        await LoginHttp.safeCenterSmsVerify(
                          code: code,
                          tmpCode: currentUri.queryParameters['tmp_token']!,
                          requestId: currentUri.queryParameters['request_id']!,
                          source: currentUri.queryParameters['source']!,
                          captchaKey: captchaKey,
                          refererUrl: url,
                        );
                    if (!context.mounted || isClosed) return;
                    if (!safeCenterSmsVerifyRes['status']) {
                      SmartDialog.showToast(
                        l10n.loginTryAnotherMethod(
                          '(${safeCenterSmsVerifyRes['code']}) '
                          '${safeCenterSmsVerifyRes['msg']}',
                        ),
                      );
                      return;
                    }
                    SmartDialog.showToast(
                      l10n.loginVerifyingAndSigningIn,
                    );
                    final oauth2AccessTokenRes =
                        await LoginHttp.oauth2AccessToken(
                          code: safeCenterSmsVerifyRes['data']['code'],
                        );
                    if (!context.mounted || isClosed) return;
                    if (!oauth2AccessTokenRes['status']) {
                      SmartDialog.showToast(
                        l10n.loginTryAnotherMethod(
                          '(${oauth2AccessTokenRes['code']}) '
                          '${oauth2AccessTokenRes['msg']}',
                        ),
                      );
                      return;
                    }
                    final data = oauth2AccessTokenRes['data'];
                    if (data['token_info'] == null ||
                        data['cookie_info'] == null) {
                      SmartDialog.showToast(
                        l10n.loginMissingIdentity(
                          '${oauth2AccessTokenRes["msg"]}\n$data',
                        ),
                      );
                      return;
                    }
                    Navigator.of(context).pop(data);
                  } finally {
                    verifying = false;
                  }
                },
                child: Text(l10n.commonConfirm),
              ),
            ],
          ),
        ).whenComplete(textFieldController.dispose);
        if (confirmed != null && _active) {
          SmartDialog.showToast(l10n.loginSavingIdentity);
          TextInput.finishAutofillContext();
          await setAccount(
            confirmed['token_info'],
            confirmed['cookie_info']['cookies'],
          );
          _finishLogin();
        }

        return;
      }
      if (data['token_info'] == null || data['cookie_info'] == null) {
        SmartDialog.showToast(
          l10n.loginMissingIdentity('${res["msg"]}\n$data'),
        );
        return;
      }
      SmartDialog.showToast(l10n.loginSavingIdentity);
      TextInput.finishAutofillContext();
      await setAccount(data['token_info'], data['cookie_info']['cookies']);
      _finishLogin();
    } else {
      // handle login result
      switch (res['code']) {
        case 0:
          // login success
          break;
        case -105:
          String captureUrl = res['data']['url'];
          Uri captureUri = Uri.parse(captureUrl);
          captchaData.token = captureUri.queryParameters['recaptcha_token']!;
          String geeGt = captureUri.queryParameters['gee_gt']!;
          String geeChallenge = captureUri.queryParameters['gee_challenge']!;

          await getCaptcha(geeGt, geeChallenge, _loginByPassword);
          break;
        default:
          SmartDialog.showToast(res['msg']);
          // login failed
          break;
      }
    }
    // }
  }

  // 短信验证码登录
  Future<void> loginBySmsCode() => _submitAlternative(_loginBySmsCode);

  Future<void> _loginBySmsCode() async {
    final l10n = Get.context!.l10n;
    if (telTextController.text.isEmpty) {
      SmartDialog.showToast(l10n.loginPhoneRequired);
      return;
    }
    if (captchaKey.isEmpty) {
      SmartDialog.showToast(l10n.loginRequestCodeFirst);
      return;
    }
    if (smsCodeTextController.text.isEmpty) {
      SmartDialog.showToast(l10n.loginVerificationCodeRequired);
      return;
    }
    if (DateTime.now().millisecondsSinceEpoch - smsSendTimestamp >
        1000 * 60 * 5) {
      SmartDialog.showToast(l10n.loginVerificationCodeExpired);
      return;
    }
    final webKeyRes = await LoginHttp.getWebKey();
    if (!_active) return;
    if (!webKeyRes['status']) {
      SmartDialog.showToast(webKeyRes['msg']);
      return;
    }
    String key = webKeyRes['data']['key'];
    final res = await LoginHttp.loginBySms(
      tel: telTextController.text,
      code: smsCodeTextController.text,
      captchaKey: captchaKey,
      cid: selectedCountryCodeId.countryId,
      key: key,
    );
    if (!_active) return;
    if (res['status']) {
      SmartDialog.showToast(l10n.loginSucceeded);
      final data = res['data'];
      await setAccount(data['token_info'], data['cookie_info']['cookies']);
      _finishLogin();
    } else {
      SmartDialog.showToast(res['msg']);
    }
  }

  // app端验证码
  Future<void> sendSmsCode() async {
    if (!_active || submitting.value) return;
    final l10n = Get.context!.l10n;
    if (telTextController.text.isEmpty) {
      SmartDialog.showToast(l10n.loginPhoneRequired);
      return;
    }
    // String? guestId;
    // final webKeyRes = await LoginHttp.getWebKey();
    // if (!webKeyRes['status']) {
    //   SmartDialog.showToast(webKeyRes['msg']);
    // } else {
    //   String key = webKeyRes['data']['key'];
    //   final guestIdRes = await LoginHttp.getGuestId(key);
    //   if (!guestIdRes['status']) {
    //     SmartDialog.showToast(guestIdRes['msg']);
    //   } else {
    //     guestId = guestIdRes['data']['guest_id'];
    //   }
    // }
    // final preCaptureRes = await LoginHttp.preCapture();
    // if (!preCaptureRes['status']) {
    //   SmartDialog.showToast("获取验证码失败，请尝试其它登录方式\n"
    //       "(${preCaptureRes['code']}) ${preCaptureRes['msg']}");
    //   return;
    // }
    // String geeGt = preCaptureRes['data']['gee_gt']!;
    // String geeChallenge = preCaptureRes['data']['gee_challenge'];
    // captchaData.token = preCaptureRes['data']['recaptcha_token']!;

    // getCaptcha(geeGt, geeChallenge, () async {

    // final safeCenterSendSmsCodeRes =
    // await LoginHttp.safeCenterSmsCode(
    //   tmpCode: currentUri.queryParameters['tmp_token']!,
    //   geeChallenge: geeChallenge,
    //   geeSeccode: captchaData.seccode!,
    //   geeValidate: captchaData.validate!,
    //   recaptchaToken: captchaData.token!,
    //   refererUrl: url,
    // );
    // if (!safeCenterSendSmsCodeRes['status']) {
    //   SmartDialog.showToast("发送短信验证码失败，请尝试其它登录方式\n"
    //       "(${safeCenterSendSmsCodeRes['code']}) ${safeCenterSendSmsCodeRes['msg']}");
    //   return;
    // }
    // SmartDialog.showToast(Get.context!.l10n.loginVerificationCodeSent);
    // captchaKey = safeCenterSendSmsCodeRes['data']['captcha_key'];

    final res = await LoginHttp.sendSmsCode(
      tel: telTextController.text,
      cid: selectedCountryCodeId.countryId,
      // deviceTouristId: guestId,
      geeValidate: captchaData.validate,
      geeSeccode: captchaData.seccode,
      geeChallenge: captchaData.geetest?.challenge,
      recaptchaToken: captchaData.token,
    );
    if (!_active) return;
    if (res['status']) {
      SmartDialog.showToast(l10n.loginVerificationCodeSent);
      smsSendTimestamp = DateTime.now().millisecondsSinceEpoch;
      smsSendCooldown.value = 60;
      captchaKey = res['data']['captcha_key'];
      smsSendCooldownTimer = Timer.periodic(const Duration(seconds: 1), (
        timer,
      ) {
        smsSendCooldown.value = 60 - timer.tick;
        if (smsSendCooldown <= 0) {
          smsSendCooldownTimer?.cancel();
          smsSendCooldown.value = 0;
        }
      });
    } else {
      // handle login result
      switch (res['code']) {
        case 0:
        case -105:
          String? captureUrl = res['data']?['recaptcha_url'];
          String? geeGt;
          String? geeChallenge;
          if (captureUrl != null && captureUrl.isNotEmpty) {
            Uri captureUri = Uri.parse(captureUrl);
            captchaData.token = captureUri.queryParameters['recaptcha_token'];
            geeGt = captureUri.queryParameters['gee_gt'];
            geeChallenge = captureUri.queryParameters['gee_challenge'];
          }

          if (!isGeeArgumentValid(geeGt, geeChallenge)) {
            if (kDebugMode) {
              debugPrint(
                'Invalid verification data: ${res["msg"]}\n'
                'Response: ${res["data"]}. Trying another endpoint.',
              );
            }
            final preCaptureRes = await LoginHttp.preCapture();
            if (!_active) return;
            if (!preCaptureRes['status'] || preCaptureRes['data'] == null) {
              SmartDialog.showToast(
                l10n.loginTryAnotherMethod(
                  '(${preCaptureRes['code']}) ${preCaptureRes['msg']} '
                  '${preCaptureRes['data']}',
                ),
              );
              return;
            }
            geeGt = preCaptureRes['data']['gee_gt'];
            geeChallenge = preCaptureRes['data']['gee_challenge'];
            captchaData.token = preCaptureRes['data']['recaptcha_token'];
          }

          if (!isGeeArgumentValid(geeGt, geeChallenge)) {
            SmartDialog.showToast(l10n.loginTryAnotherMethod(''));
            return;
          }

          getCaptcha(
            geeGt!,
            geeChallenge!,
            sendSmsCode,
            canRefreshRegistration: true,
          );
          break;
        default:
          SmartDialog.showToast(res['msg']);
          break;
      }
    }
  }

  bool isGeeArgumentValid(String? geeGt, String? geeChallenge) {
    return geeGt?.isNotEmpty == true &&
        geeChallenge?.isNotEmpty == true &&
        captchaData.token?.isNotEmpty == true;
  }

  Future<void> setAccount(Map tokenInfo, List cookieInfo) async {
    final account = LoginAccount(
      BiliCookieJar.fromList(cookieInfo),
      tokenInfo['access_token'],
      tokenInfo['refresh_token'],
    );
    await Future.wait([?account.onChange(), AnonymousAccount().delete()]);
    for (int i = 0; i < AccountType.values.length; i++) {
      if (Accounts.accountMode[i].mid == account.mid) {
        Accounts.accountMode[i] = account;
      }
    }
    if (Accounts.main.isLogin) {
      SmartDialog.showToast(Get.context!.l10n.loginSucceeded);
    } else {
      SmartDialog.showToast(Get.context!.l10n.loginSucceededSetAccountMode);
      await switchAccountDialog(Get.context!);
    }
  }

  static Future<void>? switchAccountDialog(BuildContext parentContext) {
    final l10n = parentContext.l10n;
    // if (Accounts.account.isEmpty) {
    //   SmartDialog.showToast(Get.context!.l10n.accountSignInFirst);
    //   return Get.toNamed('/loginPage');
    // }
    final selectAccount = List.of(Accounts.accountMode);
    final options = {
      AnonymousAccount(): '0',
      ...Accounts.account.toMap().map(
        (k, v) => MapEntry(v, k as String),
      ),
    };
    bool quickSelect = selectAccount.every((e) => e == selectAccount.first);
    return showDialog(
      context: parentContext,
      builder: (context) {
        final colorScheme = ColorScheme.of(context);
        return AlertDialog(
          title: Row(
            crossAxisAlignment: .start,
            children: [
              Text.rich(
                style: const TextStyle(height: 1.5),
                TextSpan(
                  children: [
                    TextSpan(text: l10n.settingsSwitchAccount),
                    TextSpan(
                      text: '\n${l10n.accountSwitchAnonymousHint}',
                      style: TextStyle(
                        fontSize: 14,
                        color: colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: .compact,
                  tapTargetSize: .shrinkWrap,
                ),
                onPressed: () {
                  quickSelect = !quickSelect;
                  (context as Element).markNeedsBuild();
                },
                child: Text(
                  quickSelect
                      ? Get.context!.l10n.accountSwitchDetailed
                      : Get.context!.l10n.accountSwitchQuick,
                ),
              ),
              IconButton(
                visualDensity: .compact,
                tooltip: context.l10n.commonLogin,
                onPressed: () async {
                  Get.back();
                  await Get.toNamed('/loginPage');
                  if (parentContext.mounted) {
                    switchAccountDialog(parentContext);
                  }
                },
                iconSize: 18,
                icon: Icon(Icons.login_outlined, color: colorScheme.secondary),
              ),
            ],
          ),
          titlePadding: const .only(left: 22, top: 16, right: 22, bottom: 3),
          contentPadding: const .symmetric(vertical: 5),
          actionsPadding: const .only(left: 16, right: 16, bottom: 10),
          content: SingleChildScrollView(
            child: AnimatedSize(
              curve: Curves.easeIn,
              alignment: .topCenter,
              duration: const Duration(milliseconds: 200),
              child: quickSelect
                  ? Builder(
                      builder: (context) => RadioGroup<Account>(
                        groupValue: selectAccount[0],
                        onChanged: (v) {
                          selectAccount.fillRange(0, selectAccount.length, v);
                          (context as Element).markNeedsBuild();
                        },
                        child: Column(
                          crossAxisAlignment: .start,
                          children: options.entries
                              .map(
                                (entry) => RadioWidget<Account>(
                                  value: entry.key,
                                  title: entry.value,
                                  mainAxisSize: .max,
                                  padding: PlatformUtils.isDesktop
                                      ? const .only(left: 12)
                                      : const .only(
                                          left: 12,
                                          top: 2,
                                          bottom: 2,
                                        ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: .start,
                      children: AccountType.values
                          .map(
                            (e) => Builder(
                              builder: (context) => RadioGroup<Account>(
                                groupValue: selectAccount[e.index],
                                onChanged: (v) {
                                  selectAccount[e.index] = v!;
                                  (context as Element).markNeedsBuild();
                                },
                                child: WrapRadioOptionsGroup<Account>(
                                  groupTitle: e.localizedTitle(l10n),
                                  options: options,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text(
                Get.context!.l10n.commonCancel,
                style: TextStyle(color: colorScheme.outline),
              ),
            ),
            TextButton(
              onPressed: () {
                Get.back();
                for (final type in AccountType.values) {
                  final index = type.index;
                  final account = quickSelect
                      ? selectAccount.first
                      : selectAccount[index];
                  if (account != Accounts.accountMode[index]) {
                    Accounts.set(type, account);
                  }
                }
              },
              child: Text(l10n.commonConfirm),
            ),
          ],
        );
      },
    );
  }
}
