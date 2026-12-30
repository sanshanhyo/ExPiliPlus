import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/common/widgets/glass_routes.dart';

import 'dart:async';
import 'dart:convert' show jsonDecode;
import 'dart:io' show Platform;

import 'package:yuri/http/browser_ua.dart';
import 'package:yuri/pages/login/geetest/geetest_html.dart';
import 'package:yuri/services/app_webview_environment.dart';
import 'package:yuri/plugin/linux_webview.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:gt3_flutter_plugin/gt3_flutter_plugin.dart';
import 'package:material_ui/material_ui.dart';

class GeetestWebviewDialog extends StatefulWidget {
  const GeetestWebviewDialog(this.gt, this.challenge, {super.key});

  final String gt;
  final String challenge;

  @override
  State<GeetestWebviewDialog> createState() => _GeetestWebviewDialogState();

  static Future<Map<String, dynamic>?> geetest(String gt, String challenge) {
    if (Platform.isIOS) {
      return Gt3FlutterPlugin.verify(
        gt,
        challenge,
        onClose: () {
          final context = Get.context;
          if (context != null) {
            SmartDialog.showToast(context.l10n.loginCaptchaCancelled);
          }
        },
        onError: () {
          final context = Get.context;
          if (context != null) {
            SmartDialog.showToast(context.l10n.loginCaptchaLoadFailed);
          }
        },
      );
    }
    return showGlassDialog<Map<String, dynamic>>(
      context: Get.context!,
      builder: (context) => GeetestWebviewDialog(gt, challenge),
    );
  }
}

class _GeetestWebviewDialogState extends State<GeetestWebviewDialog> {
  Timer? _loadTimer;
  int _attempt = 0;
  bool _failed = false;
  bool _loading = true;
  bool _completed = false;
  late String _html;

  @override
  void initState() {
    super.initState();
    _startAttempt();
  }

  void _startAttempt() {
    _loadTimer?.cancel();
    _attempt++;
    _failed = false;
    _loading = true;
    _html = buildGeetestHtml(
      gt: widget.gt,
      challenge: widget.challenge,
      linux: defaultTargetPlatform == TargetPlatform.linux,
    );
    final attempt = _attempt;
    _loadTimer = Timer(const Duration(seconds: 30), () => _fail(attempt));
  }

  bool _isActive(int attempt) =>
      mounted &&
      !_completed &&
      !_failed &&
      attempt == _attempt &&
      ModalRoute.of(context)?.isCurrent == true;

  void _fail(int attempt) {
    if (!_isActive(attempt)) return;
    _loadTimer?.cancel();
    setState(() => _failed = true);
  }

  void _handleMessage(int attempt, String name, dynamic data) {
    if (!_isActive(attempt)) return;
    switch (name) {
      case 'ready':
        // The user can take as long as needed to solve a loaded challenge.
        _loadTimer?.cancel();
        setState(() => _loading = false);
      case 'success':
        if (data is Map<String, dynamic> &&
            data['geetest_validate'] is String &&
            (data['geetest_validate'] as String).isNotEmpty) {
          _completed = true;
          _loadTimer?.cancel();
          Navigator.of(context).pop(data);
        } else {
          _fail(attempt);
        }
      case 'error':
        _fail(attempt);
      case 'close':
        _close();
    }
  }

  void _close() {
    if (_completed || ModalRoute.of(context)?.isCurrent != true) return;
    _completed = true;
    _loadTimer?.cancel();
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _loadTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final attempt = _attempt;
    final Widget content;
    if (_failed) {
      content = Center(
        child: AlertDialog(
          title: Text(context.l10n.loginVerificationTitle),
          content: Text(context.l10n.loginVerificationLoadFailed),
          actions: [
            TextButton(
              onPressed: _close,
              child: Text(context.l10n.commonClose),
            ),
            TextButton(
              onPressed: () => setState(_startAttempt),
              child: Text(context.l10n.commonTapToRetry),
            ),
          ],
        ),
      );
    } else if (defaultTargetPlatform == TargetPlatform.linux) {
      content = AlertDialog(
        title: Text(context.l10n.loginVerificationTitle),
        content: SizedBox(
          width: 300,
          height: 400,
          child: LinuxWebview(
            key: ValueKey(attempt),
            initialHtml: _html,
            userAgent: BrowserUa.mob,
            incognito: true,
            onLoadFailed: (_, _) => _fail(attempt),
            onWebMessageReceived: (msg) {
              final message = msg.toString();
              final separator = message.indexOf(':');
              if (separator < 0) return;
              try {
                _handleMessage(
                  attempt,
                  message.substring(0, separator),
                  jsonDecode(message.substring(separator + 1)),
                );
              } catch (_) {
                _fail(attempt);
              }
            },
          ),
        ),
      );
    } else {
      content = InAppWebView(
        key: ValueKey(attempt),
        webViewEnvironment: AppWebViewEnvironment.current,
        initialSettings: InAppWebViewSettings(
          clearCache: true,
          useOnRenderProcessGone: true,
          javaScriptEnabled: true,
          forceDark: ForceDark.AUTO,
          useHybridComposition: true,
          algorithmicDarkeningAllowed: true,
          useShouldOverrideUrlLoading: true,
          userAgent: BrowserUa.mob,
          mixedContentMode: .MIXED_CONTENT_ALWAYS_ALLOW,

          incognito: true,
          allowFileAccess: false,
          allowsLinkPreview: false,
          allowContentAccess: false,
          useOnDownloadStart: false,
          geolocationEnabled: false,
          thirdPartyCookiesEnabled: false,
          enterpriseAuthenticationAppLinkPolicyEnabled: false,
          saveFormData: false,
          safeBrowsingEnabled: false,
          isFraudulentWebsiteWarningEnabled: false,
          domStorageEnabled: false,
          databaseEnabled: false,
          cacheEnabled: false,
          cacheMode: .LOAD_NO_CACHE,

          horizontalScrollBarEnabled: false,
          verticalScrollBarEnabled: false,
          overScrollMode: .NEVER,

          pageZoom: Platform.isIOS ? 3 : 1,
        ),
        initialData: InAppWebViewInitialData(data: _html),
        onWebViewCreated: (controller) {
          for (final name in ['ready', 'success', 'error', 'close']) {
            controller.addJavaScriptHandler(
              handlerName: name,
              callback: (args) => _handleMessage(
                attempt,
                name,
                args.isEmpty ? null : args.first,
              ),
            );
          }
        },
        onReceivedError: (_, request, error) {
          if (request.isForMainFrame == true) _fail(attempt);
        },
        onReceivedHttpError: (_, request, response) {
          if (request.isForMainFrame == true) _fail(attempt);
        },
        onRenderProcessGone: (_, detail) => _fail(attempt),
        onWebContentProcessDidTerminate: (_) => _fail(attempt),
      );
    }
    return Stack(
      children: [
        Positioned.fill(child: content),
        if (_loading && !_failed)
          const Positioned.fill(
            child: IgnorePointer(
              child: Center(child: GlassMotion.dots()),
            ),
          ),
        Positioned(
          left: 8,
          top: 8,
          child: IconButton(
            icon: const Icon(Icons.close),
            onPressed: _close,
            tooltip: context.l10n.commonClose,
          ),
        ),
      ],
    );
  }
}
