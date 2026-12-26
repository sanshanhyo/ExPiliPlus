import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/pages/login/mobile_login.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/view_insets_safe_area.dart';
import 'package:ex_piliplus/common/constants.dart';
import 'package:ex_piliplus/common/dial_prefix.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/pages/login/controller.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/widget_ext.dart';
import 'package:ex_piliplus/utils/image_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import 'package:url_launcher/url_launcher.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key})
    : onSignedIn = null,
      loadQr = true,
      _forceMobile = false;

  @visibleForTesting
  const LoginPage.mobilePreview({super.key})
    : onSignedIn = null,
      loadQr = false,
      _forceMobile = true;

  final bool _forceMobile;

  const LoginPage.inGuide({
    super.key,
    required VoidCallback this.onSignedIn,
    this.loadQr = true,
  }) : _forceMobile = false;

  final VoidCallback? onSignedIn;
  final bool loadQr;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  late final LoginPageController _loginPageCtr;
  bool get _inGuide => widget.onSignedIn != null;
  bool get _mobile =>
      !_inGuide && (widget._forceMobile || PlatformUtils.isMobile);
  ModalRoute<dynamic>? _route;

  @override
  void initState() {
    super.initState();
    if (_inGuide) {
      _loginPageCtr = LoginPageController(
        isLoginStepActive: () => mounted && (_route?.isCurrent ?? false),
        onSignedIn: widget.onSignedIn,
        loadQr: widget.loadQr,
      )..onStart();
      // The guide already presents the password and QR fields side by side.
      _loginPageCtr.tabController.index = 1;
    } else {
      _loginPageCtr = Get.put(LoginPageController(loadQr: widget.loadQr));
    }
  }

  @override
  void dispose() {
    if (_inGuide) _loginPageCtr.onDelete();
    super.dispose();
  }

  // 二维码生成时间
  bool showPassword = false;
  GlobalKey globalKey = GlobalKey();
  late bool isPortrait;
  late ThemeData theme;
  late EdgeInsets padding;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    _loginPageCtr.didChangeDependencies(context);
    theme = Theme.of(context);
    isPortrait = MediaQuery.isPortraitOf(context);
    padding =
        MediaQuery.viewPaddingOf(context).copyWith(top: 0) +
        const EdgeInsets.only(bottom: 25);
  }

  Widget loginByQRCode() {
    return Column(
      children: [
        const SizedBox(height: 20),
        Text(context.l10n.loginWithQr),
        const SizedBox(height: 20),
        Obx(
          () => Text(
            context.l10n.loginQrExpiresIn(_loginPageCtr.qrCodeLeftTime),
            style: TextStyle(
              fontFeatures: const [FontFeature.tabularFigures()],
              color: _mobile
                  ? theme.colorScheme.primary
                  : theme.colorScheme.primaryFixedDim,
            ),
          ),
        ),
        const SizedBox(height: 5),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton.icon(
              onPressed: widget.loadQr ? _loginPageCtr.refreshQRCode : null,
              icon: const Icon(Icons.refresh),
              label: Text(context.l10n.loginRefreshQr),
            ),
            TextButton.icon(
              onPressed: () async {
                final code = _loginPageCtr.codeInfo.value.dataOrNull;
                if (code == null) return;
                SmartDialog.showLoading(
                  msg: context.l10n.loginGeneratingScreenshot,
                );
                final boundary =
                    globalKey.currentContext!.findRenderObject()
                        as RenderRepaintBoundary;
                final image = await boundary.toImage(pixelRatio: 3);
                final byteData = await image.toByteData(format: .png);
                final pngBytes = byteData!.buffer.asUint8List();
                image.dispose();
                SmartDialog.dismiss();
                final picName =
                    "${Constants.appName}_loginQRCode_${code.authCode.hashCode.toUnsigned(32).toRadixString(16)}";
                ImageUtils.saveByteImg(bytes: pngBytes, fileName: picName);
              },
              icon: const Icon(Icons.save),
              label: Text(context.l10n.loginSaveToGallery),
            ),
            if (kDebugMode || PlatformUtils.isMobile)
              TextButton.icon(
                onPressed: () {
                  final code = _loginPageCtr.codeInfo.value.dataOrNull;
                  if (code == null) return;
                  PageUtils.launchURL(
                    'bilibili://browser?url=${Uri.encodeComponent(code.url)}',
                    mode: LaunchMode.externalNonBrowserApplication,
                  );
                },
                icon: const Icon(Icons.open_in_browser_outlined),
                label: Text(context.l10n.loginOpenInAnotherApp),
              ),
          ],
        ),
        RepaintBoundary(
          key: globalKey,
          child: Obx(
            () => switch (_loginPageCtr.codeInfo.value) {
              Loading() when !widget.loadQr => const Icon(Icons.qr_code_2),
              Loading() => const SizedBox(
                height: 200,
                width: 200,
                child: m3eLoading,
              ),
              Success(:final response) => Container(
                width: 200,
                height: 200,
                color: Colors.white,
                padding: const EdgeInsets.all(8),
                child: PrettyQrView.data(
                  data: response.url,
                  decoration: const PrettyQrDecoration(
                    shape: PrettyQrSquaresSymbol(
                      color: Colors.black87,
                    ),
                  ),
                ),
              ),
              Error(:final errMsg) => HttpError(
                isSliver: false,
                errMsg: errMsg,
                onReload: _loginPageCtr.refreshQRCode,
              ),
            },
          ),
        ),
        const SizedBox(height: 10),
        Obx(
          () => Text(
            _loginPageCtr.statusQRCode.value,
            style: TextStyle(
              color: _mobile
                  ? theme.colorScheme.primary
                  : theme.colorScheme.secondaryFixedDim,
            ),
          ),
        ),
        if (_mobile)
          TextButton.icon(
            onPressed: () {
              final url = _loginPageCtr.codeInfo.value.dataOrNull?.url;
              if (url != null) {
                Utils.copyText(url, toastText: context.l10n.loginQrCopiedHint);
              }
            },
            icon: const Icon(Icons.copy_rounded),
            label: Text(context.l10n.commonCopyLink),
          )
        else if (!_inGuide)
          Obx(
            () {
              final url = _loginPageCtr.codeInfo.value.dataOrNull?.url ?? '';
              return GestureDetector(
                onTap: () => Utils.copyText(
                  url,
                  toastText: context.l10n.loginQrCopiedHint,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 20,
                  ),
                  child: Text(
                    url,
                    style: theme.textTheme.labelSmall!.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                ),
              );
            },
          ),
        if (!_mobile)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              context.l10n.loginTrustedSourceNotice(Constants.appName),
              style: theme.textTheme.labelSmall!.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ),
      ],
    );
  }

  Widget loginByCookie() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 20),
        Text(context.l10n.loginWithCookie),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            context.l10n.loginCookieLimit,
            style: theme.textTheme.labelMedium!.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: TextField(
            minLines: 1,
            maxLines: 10,
            controller: _loginPageCtr.cookieTextController,
            autofocus: _mobile,
            inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r"\s"))],
            decoration: glassInput(
              context,
              InputDecoration(
                prefixIcon: const Icon(Icons.cookie_outlined),
                border: const UnderlineInputBorder(),
                labelText: 'Cookie',
                suffixIcon: IconButton(
                  onPressed: _loginPageCtr.cookieTextController.clear,
                  icon: const Icon(Icons.clear),
                ),
              ),
            ),
          ),
        ),
        _loginButton(_loginPageCtr.loginByCookie),
      ],
    );
  }

  Widget loginByPassword() {
    return Column(
      children: [
        const SizedBox(height: 20),
        Text(context.l10n.loginWithPassword),
        const SizedBox(height: 20),
        Padding(
          padding: const .symmetric(horizontal: 20),
          child: AutofillGroup(
            child: Column(
              spacing: 10,
              children: [
                TextField(
                  controller: _loginPageCtr.usernameTextController,
                  autofocus: _mobile,
                  autofillHints: const [
                    AutofillHints.telephoneNumber,
                    AutofillHints.email,
                  ],
                  inputFormatters: [
                    FilteringTextInputFormatter.deny(RegExp(r"\s")),
                  ],
                  decoration: glassInput(
                    context,
                    InputDecoration(
                      prefixIcon: const Icon(Icons.account_box),
                      border: const UnderlineInputBorder(),
                      labelText: context.l10n.loginAccount,
                      hintText: context.l10n.loginEmailOrPhone,
                      suffixIcon: IconButton(
                        onPressed: _loginPageCtr.usernameTextController.clear,
                        icon: const Icon(Icons.clear),
                      ),
                    ),
                  ),
                ),
                TextField(
                  obscureText: !showPassword,
                  keyboardType: TextInputType.visiblePassword,
                  inputFormatters: [
                    FilteringTextInputFormatter.deny(RegExp(r"\s")),
                  ],
                  controller: _loginPageCtr.passwordTextController,
                  autofillHints: const [AutofillHints.password],
                  decoration: glassInput(
                    context,
                    InputDecoration(
                      prefixIcon: const Icon(Icons.password),
                      border: const UnderlineInputBorder(),
                      labelText: context.l10n.loginPassword,
                      suffixIcon: IconButton(
                        onPressed: _loginPageCtr.passwordTextController.clear,
                        icon: const Icon(Icons.clear),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Checkbox(
                  value: showPassword,
                  onChanged: (value) => setState(() => showPassword = value!),
                ),
                Flexible(child: Text(context.l10n.loginShowPassword)),
              ],
            ),
            TextButton(
              onPressed: () {
                //https://passport.bilibili.com/h5-app/passport/login/findPassword
                //https://passport.bilibili.com/passport/findPassword
                showGlassDialog(
                  context: context,
                  builder: (context) => SimpleDialog(
                    clipBehavior: Clip.hardEdge,
                    title: Text(context.l10n.loginForgotPasswordQuestion),
                    contentPadding: const .only(top: 2, bottom: 16),
                    children: [
                      Padding(
                        padding: const .fromLTRB(25, 0, 25, 10),
                        child: Text(context.l10n.loginForgotPasswordHint),
                      ),
                      ListTile(
                        title: Text(
                          context.l10n.loginRecoverPasswordMobile,
                        ),
                        leading: const Icon(Icons.smartphone_outlined),
                        subtitle: const Text(
                          'https://passport.bilibili.com/h5-app/passport/login/findPassword',
                        ),
                        dense: false,
                        onTap: () => Get
                          ..back()
                          ..toNamed(
                            '/webview',
                            parameters: {
                              'url': 'https://passport.bilibili.com/h5-app/passport/login/findPassword',
                              'type': 'url',
                              'pageTitle':
                                  context.l10n.loginForgotPasswordQuestion,
                            },
                          ),
                      ),
                      ListTile(
                        title: Text(context.l10n.loginRecoverPasswordDesktop),
                        leading: const Icon(Icons.desktop_windows_outlined),
                        subtitle: const Text(
                          'https://passport.bilibili.com/pc/passport/findPassword',
                        ),
                        dense: false,
                        onTap: () => Get
                          ..back()
                          ..toNamed(
                            '/webview',
                            parameters: {
                              'url': 'https://passport.bilibili.com/pc/passport/findPassword',
                              'type': 'url',
                              'pageTitle':
                                  context.l10n.loginForgotPasswordQuestion,
                              'uaType': 'pc',
                            },
                          ),
                      ),
                    ],
                  ),
                );
              },
              child: Text(context.l10n.loginForgotPasswordQuestion),
            ),
          ],
        ),
        _loginButton(_loginPageCtr.loginByPassword),
        const SizedBox(height: 20),
        if (!_mobile)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              context.l10n.loginPasswordSecurityNotice(Constants.appName),
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall!.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ),
      ],
    );
  }

  bool get _compactSms =>
      (_inGuide || _mobile) &&
      (MediaQuery.sizeOf(context).width < 500 ||
          MediaQuery.textScalerOf(context).scale(14) > 18);

  Widget _smsButton() => Obx(
    () => TextButton.icon(
      onPressed: _loginPageCtr.smsSendCooldown > 0
          ? null
          : _loginPageCtr.sendSmsCode,
      icon: const Icon(Icons.send),
      label: Text(
        _loginPageCtr.smsSendCooldown > 0
            ? context.l10n.loginWaitSeconds(
                _loginPageCtr.smsSendCooldown,
              )
            : context.l10n.loginGetVerificationCode,
      ),
    ),
  );

  Widget loginBySmS() {
    return Column(
      children: [
        const SizedBox(height: 20),
        Text(context.l10n.loginWithSms),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: DecoratedBox(
            decoration: _mobile
                ? const BoxDecoration()
                : UnderlineTabIndicator(
                    borderSide: BorderSide(
                      color: theme.colorScheme.outline.withValues(alpha: 0.4),
                    ),
                  ),
            child: Row(
              children: [
                const SizedBox(width: 12),
                Builder(
                  builder: (context) {
                    final locale = Localizations.localeOf(context);
                    final useSimplifiedCountryName =
                        locale.languageCode == 'zh' &&
                        locale.scriptCode != 'Hant';
                    String countryName(
                      ({int id, String cname, int countryId}) item,
                    ) => useSimplifiedCountryName
                        ? item.cname
                        : context.l10n.loginCountryOrRegion;
                    return glassPopupButton(
                      padding: EdgeInsets.zero,
                      tooltip: context.l10n.loginCountryCodeTooltip(
                        countryName(_loginPageCtr.selectedCountryCodeId),
                        _loginPageCtr.selectedCountryCodeId.countryId,
                      ),
                      onSelected: (item) {
                        _loginPageCtr.selectedCountryCodeId = item;
                        (context as Element).markNeedsBuild();
                      },
                      initialValue: _loginPageCtr.selectedCountryCodeId,
                      itemBuilder: (_) => Login.dialPrefix.map((item) {
                        return PopupMenuItem(
                          value: item,
                          child: Row(
                            children: [
                              Expanded(child: Text(countryName(item))),
                              Text("+${item.countryId}"),
                            ],
                          ),
                        );
                      }).toList(),
                      child: Row(
                        children: [
                          Icon(
                            Icons.phone,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 12),
                          Text(
                            "+${_loginPageCtr.selectedCountryCodeId.countryId}",
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(width: 6),
                SizedBox(
                  height: 24,
                  child: VerticalDivider(
                    color: theme.colorScheme.outline.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: _loginPageCtr.telTextController,
                    autofocus: _mobile,
                    keyboardType: TextInputType.number,
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    decoration: glassInput(
                      context,
                      InputDecoration(
                        border: InputBorder.none,
                        labelText: context.l10n.loginPhoneNumber,
                        suffixIcon: IconButton(
                          onPressed: _loginPageCtr.telTextController.clear,
                          icon: const Icon(Icons.clear),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: DecoratedBox(
            decoration: _mobile
                ? const BoxDecoration()
                : UnderlineTabIndicator(
                    borderSide: BorderSide(
                      color: theme.colorScheme.outline.withValues(alpha: 0.4),
                    ),
                  ),
            child: Row(
              children: [
                Expanded(
                  child: GlassCodeField(
                    controller: _loginPageCtr.smsCodeTextController,
                    label: context.l10n.loginVerificationCode,
                  ),
                ),
                if (!_compactSms) _smsButton(),
              ],
            ),
          ),
        ),
        if (_compactSms) _smsButton(),
        const SizedBox(height: 20),
        _loginButton(_loginPageCtr.loginBySmsCode),
        const SizedBox(height: 20),
        if (!_mobile)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              context.l10n.loginSmsPrivacyNotice(Constants.appName),
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall!.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ),
      ],
    );
  }

  Widget _loginButton(VoidCallback submit) {
    if (!_mobile) {
      return OutlinedButton.icon(
        onPressed: submit,
        icon: const Icon(Icons.login),
        label: Text(context.l10n.loginTitle),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: SizedBox(
        width: double.infinity,
        height: 52,
        child: Obx(
          () => FilledButton(
            onPressed: _loginPageCtr.submitting.value ? null : submit,
            child: _loginPageCtr.submitting.value
                ? const GlassMotion.ring()
                : Text(context.l10n.loginTitle),
          ),
        ),
      ),
    );
  }

  Widget _mobileLogin() => Obx(
    () => MobileLogin(
      busy: _loginPageCtr.submitting.value,
      onMethod: (index) {
        if (index != 2) _loginPageCtr.stopQRCode();
        _loginPageCtr.tabController.index = index ?? 0;
        if (index != 0) showPassword = false;
      },
      form: (index) => switch (index) {
        0 => loginByPassword(),
        1 => loginBySmS(),
        2 => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: GlassSurface(
            radius: 26,
            level: GlassLevel.light,
            child: loginByQRCode(),
          ),
        ),
        _ => loginByCookie(),
      },
    ),
  );

  Widget _guideContent() {
    final l10n = context.l10n;
    final tabs = _loginPageCtr.tabController;
    return Obx(
      () => AbsorbPointer(
        absorbing: _loginPageCtr.submitting.value,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TabBar(
              key: const ValueKey('guide-login-tabs'),
              controller: tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              onTap: (_) => FocusScope.of(context).unfocus(),
              tabs: [
                Tab(text: l10n.loginPasswordTab),
                Tab(text: l10n.loginSmsTab),
                Tab(text: l10n.loginQrTab),
                const Tab(text: 'Cookie'),
              ],
            ),
            ListenableBuilder(
              listenable: tabs,
              builder: (context, _) => KeyedSubtree(
                key: ValueKey(tabs.index),
                child: switch (tabs.index) {
                  0 => loginByPassword(),
                  1 => loginBySmS(),
                  2 => loginByQRCode(),
                  _ => loginByCookie(),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_inGuide) return _guideContent();
    if (_mobile) return _mobileLogin();
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: context.l10n.commonClose,
          icon: const Icon(Icons.close_outlined),
          onPressed: Get.back,
        ),
        title: Row(
          children: [
            Text(context.l10n.loginTitle),
            if (!isPortrait)
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TabBar(
                    isScrollable: true,
                    dividerHeight: 0,
                    tabs: [
                      Tab(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.password),
                            Text(' ${context.l10n.loginPasswordTab}'),
                          ],
                        ),
                      ),
                      Tab(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.sms_outlined),
                            Text(' ${context.l10n.loginSmsTab}'),
                          ],
                        ),
                      ),
                      Tab(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.qr_code),
                            Text(' ${context.l10n.loginQrTab}'),
                          ],
                        ),
                      ),
                      const Tab(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.cookie_outlined),
                            Text(' Cookie'),
                          ],
                        ),
                      ),
                    ],
                    controller: _loginPageCtr.tabController,
                  ),
                ),
              ),
          ],
        ),
      ),
      body: Column(
        children: [
          if (isPortrait)
            TabBar(
              tabs: [
                Tab(
                  icon: Icon(Icons.password),
                  text: context.l10n.loginPassword,
                ),
                Tab(
                  icon: Icon(Icons.sms_outlined),
                  text: context.l10n.loginSmsTab,
                ),
                Tab(icon: Icon(Icons.qr_code), text: context.l10n.loginQrTab),
                Tab(icon: Icon(Icons.cookie_outlined), text: 'Cookie'),
              ],
              controller: _loginPageCtr.tabController,
            ),
          Expanded(
            child: NotificationListener<ScrollStartNotification>(
              onNotification: (notification) {
                if (notification.metrics.axis == Axis.horizontal) {
                  FocusScope.of(context).unfocus();
                }
                return false;
              },
              child: ViewInsetsSafeArea(
                child: tabBarView(
                  controller: _loginPageCtr.tabController,
                  children: [
                    tabViewOuter(loginByPassword()),
                    tabViewOuter(loginBySmS()),
                    tabViewOuter(loginByQRCode()),
                    tabViewOuter(loginByCookie()),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget tabViewOuter(Widget child) {
    return SingleChildScrollView(
      padding: padding,
      child: child.constraintWidth(),
    );
  }
}
