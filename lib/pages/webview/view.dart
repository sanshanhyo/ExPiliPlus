import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/tool_app_bar.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';

import 'dart:io' show Platform;

import 'package:ex_piliplus/common/widgets/selection_text.dart';
import 'package:ex_piliplus/http/browser_ua.dart';
import 'package:ex_piliplus/services/app_webview_environment.dart';
import 'package:ex_piliplus/models/common/webview_menu_type.dart';
import 'package:ex_piliplus/pages/webview/prediction_navigation.dart';
import 'package:ex_piliplus/utils/app_scheme.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/login_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/prediction_square.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:ex_piliplus/utils/extension/num_ext.dart';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:desktop_webview_window/desktop_webview_window.dart' as dww;

class WebviewPage extends StatefulWidget {
  const WebviewPage({
    super.key,
    this.url,
    this.oid,
    this.title,
    this.userAgent,
    this.headlessWebView,
  });

  // note
  final String? url;
  final int? oid;
  final String? title;
  final String? userAgent;
  final HeadlessInAppWebView? headlessWebView;

  static Future<dww.Webview?> openLinux({
    required String url,
    String? title,
    int? oid,
    bool inApp = false,
    bool off = false,
    VoidCallback? onClose,
    VoidCallback? onFinish,
  }) async {
    if (!Platform.isLinux) return null;
    try {
      final webview = await dww.WebviewWindow.create(
        configuration: dww.CreateConfiguration(
          windowWidth: 1080,
          windowHeight: 760,
          title: title ?? url,
        ),
      );
      webview.onClose.whenComplete(() => onClose?.call());
      webview.launch(url);
      return webview;
    } catch (e) {
      if (kDebugMode) debugPrint('Linux Webview open error: $e');
      SmartDialog.showToast('无法启动网页窗口: $e');
      return null;
    }
  }

  @override
  State<WebviewPage> createState() => _WebviewPageState();
}

class _WebviewPageState extends State<WebviewPage> {
  late final String _url = widget.url ?? Get.parameters['url'] ?? '';
  late final String? userAgent;
  final RxString title = ''.obs;
  final RxDouble progress = 1.0.obs;
  bool _inApp = false;
  bool _off = false;
  late final bool _isPredictionFlow = PredictionSquare.isOfficialUrl(
    Uri.tryParse(_url) ?? Uri(),
  );
  late final String? _predictionQuestion = _isPredictionFlow
      ? Get.parameters['predictionQuestion']
      : null;
  bool _predictionAutoStarted = false;
  bool _predictionOpening = false;
  bool _externalLinkConfirmationOpen = false;

  InAppWebViewController? _webViewController;

  static final _prefixRegex = RegExp(
    r'^(?!(https?://))\S+://',
    caseSensitive: false,
  );

  @override
  void initState() {
    super.initState();
    // Desktop participation uses the WebView's normal platform user agent.
    userAgent = _isPredictionFlow && (Platform.isMacOS || Platform.isWindows)
        ? widget.userAgent
        : widget.userAgent ??
              switch (Get.parameters['uaType']) {
                'pc' => BrowserUa.pc,
                'mob' => BrowserUa.mob,
                _ => BrowserUa.platform,
              };
    if (Get.arguments case final Map map) {
      _inApp = map['inApp'] ?? false;
      _off = map['off'] ?? false;
    }
  }

  @override
  void dispose() {
    _webViewController = null;
    super.dispose();
  }

  Future<void> _openPredictionQuestion({bool automatic = false}) async {
    final controller = _webViewController;
    final question = _predictionQuestion;
    if (controller == null ||
        question == null ||
        question.isEmpty ||
        _predictionOpening) {
      return;
    }
    _predictionOpening = true;
    try {
      final loadedCount =
          int.tryParse(Get.parameters['predictionLoadedCount'] ?? '') ?? 20;
      final scrollLimit = (loadedCount.clamp(20, 2000) / 20).ceil();
      final deadline = DateTime.now().add(
        Duration(seconds: (10 + scrollLimit * 3).clamp(10, 120)),
      );
      var scrolls = 0;
      int? previousScrollCount;
      do {
        if (!mounted || _webViewController != controller) return;
        final uri = await controller.getUrl().timeout(
          const Duration(seconds: 5),
        );
        if (uri == null || !PredictionSquare.isOfficialUrl(uri)) {
          if (!automatic && mounted) {
            SmartDialog.showToast(
              context.l10n.predictionSquareResumeAfterLogin,
            );
          }
          return;
        }
        final result = await controller
            .evaluateJavascript(
              source: PredictionSquare.openQuestionScript(
                question,
                loadMore: scrolls < scrollLimit,
                previousScrollCount: previousScrollCount,
              ),
            )
            .timeout(const Duration(seconds: 5));
        if (result == 'opened') return;
        if (result == 'ambiguous' || result == 'end') break;
        if (result is String && result.startsWith('scrolled:')) {
          previousScrollCount = int.tryParse(result.substring(9));
          scrolls++;
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      } while (DateTime.now().isBefore(deadline));
      if (mounted) {
        SmartDialog.showToast(context.l10n.predictionSquareQuestionNotFound);
      }
    } catch (_) {
      if (mounted && !automatic) {
        SmartDialog.showToast(context.l10n.predictionSquareQuestionNotFound);
      }
    } finally {
      _predictionOpening = false;
    }
  }

  Future<void> _confirmPredictionExternalLink(String url) async {
    if (_externalLinkConfirmationOpen || !mounted) return;
    _externalLinkConfirmationOpen = true;
    try {
      final open = await showGlassDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(context.l10n.webExternalLinkConfirm),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(context.l10n.commonCancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(context.l10n.webOpen),
            ),
          ],
        ),
      );
      if (open == true && mounted) {
        await PageUtils.launchURL(url);
      }
    } finally {
      _externalLinkConfirmationOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (Platform.isLinux) {
      return Scaffold(
        appBar: AppBar(),
        resizeToAvoidBottomInset: false,
        body: Center(
          child: TextButton(
            onPressed: () => PageUtils.launchURL(_url),
            child: const Text('unsupported'),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: widget.url != null && widget.headlessWebView == null
          ? null
          : toolAppBar(
              title: Obx(
                () => Text(
                  title.value.isNotEmpty ? title.value : _url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              bottom: PreferredSize(
                preferredSize: PlatformUtils.isMobile
                    ? const Size.fromHeight(3)
                    : Size.zero,
                child: Obx(
                  () => progress.value < 1
                      ? PlatformUtils.isMobile
                            ? GlassProgress(value: progress.value, height: 3)
                            : LinearProgressIndicator(value: progress.value)
                      : const SizedBox.shrink(),
                ),
              ),
              actions: [
                if (_predictionQuestion case final question?
                    when question.isNotEmpty)
                  IconButton(
                    tooltip: context.l10n.predictionSquareOpenQuestion,
                    onPressed: _openPredictionQuestion,
                    icon: const Icon(Icons.my_location),
                  ),
                glassPopupButton(
                  onSelected: (item) async {
                    final l10n = context.l10n;
                    switch (item) {
                      case WebviewMenuItem.refresh:
                        _webViewController?.reload();
                        break;
                      case WebviewMenuItem.copy:
                        WebUri? uri = await _webViewController?.getUrl();
                        if (uri != null) {
                          Utils.copyText(uri.toString());
                        }
                        break;
                      case WebviewMenuItem.openInBrowser:
                        WebUri? uri = await _webViewController?.getUrl();
                        if (uri != null) {
                          PageUtils.launchURL(uri.toString());
                        }
                        break;
                      case WebviewMenuItem.clearCache:
                        try {
                          await InAppWebViewController.clearAllCache();
                          await _webViewController?.clearHistory();
                          SmartDialog.showToast(l10n.webCacheCleared);
                        } catch (e) {
                          SmartDialog.showToast(e.toString());
                        }
                        break;
                      case WebviewMenuItem.goBack:
                        if (await _webViewController?.canGoBack() == true) {
                          _webViewController?.goBack();
                        } else {
                          Get.back();
                        }
                        break;
                      case WebviewMenuItem.resetCookie:
                        await LoginUtils.setWebCookie();
                        SmartDialog.showToast(
                          l10n.webCookieResetSucceeded,
                        );
                        break;
                    }
                  },
                  itemBuilder: (context) => <PopupMenuEntry<WebviewMenuItem>>[
                    ...WebviewMenuItem.values
                        .take(WebviewMenuItem.values.length - 1)
                        .map(
                          (item) => PopupMenuItem(
                            value: item,
                            child: Text(item.localizedTitle(context.l10n)),
                          ),
                        ),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: WebviewMenuItem.goBack,
                      child: Text(
                        WebviewMenuItem.goBack.localizedTitle(context.l10n),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
      body: SafeArea(
        child: Column(
          children: [
            if (_isPredictionFlow)
              MaterialBanner(
                content: Text(
                  [
                    if (_predictionQuestion case final question?
                        when question.isNotEmpty)
                      question,
                    context.l10n.predictionSquareFindQuestionInBrowser,
                  ].join('\n'),
                ),
                actions: [
                  FilledButton.icon(
                    onPressed: () => PageUtils.launchURL(_url),
                    icon: const Icon(Icons.open_in_browser),
                    label: Text(
                      context.l10n.predictionSquareParticipateInBrowser,
                    ),
                  ),
                ],
              ),
            Expanded(
              child: InAppWebView(
                webViewEnvironment: AppWebViewEnvironment.current,
                headlessWebView: widget.headlessWebView,
                initialSettings: InAppWebViewSettings(
                  clearCache: true,
                  javaScriptEnabled: true,
                  forceDark: ForceDark.AUTO,
                  useHybridComposition: false,
                  algorithmicDarkeningAllowed: true,
                  useShouldOverrideUrlLoading: true,
                  userAgent: userAgent,
                  mixedContentMode: MixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
                ),
                initialUrlRequest: widget.headlessWebView == null
                    ? URLRequest(
                        url: WebUri.uri(Uri.tryParse(_url) ?? Uri()),
                      )
                    : null,
                onWebViewCreated: (InAppWebViewController controller) {
                  _webViewController = controller;
                  controller
                    ..addJavaScriptHandler(
                      handlerName: 'finishButtonClicked',
                      callback: (args) {
                        Get.back();
                      },
                    )
                    ..addJavaScriptHandler(
                      handlerName: 'infoBarClicked',
                      callback: (args) async {
                        WebUri? uri = await controller.getUrl();
                        if (uri != null) {
                          String? oid = uri.queryParameters['oid'];
                          if (oid != null) {
                            PiliScheme.videoPush(int.parse(oid), null);
                          }
                        }
                      },
                    );
                },
                onProgressChanged: (controller, progress) {
                  this.progress.value = progress / 100;
                },
                onTitleChanged: (controller, title) {
                  this.title.value = title ?? '';
                },
                onCloseWindow: (controller) => Get.back(),
                onLoadStop: (controller, uri) {
                  final url = uri.toString();
                  if (widget.headlessWebView == null &&
                      !_predictionAutoStarted &&
                      _predictionQuestion != null &&
                      uri != null &&
                      PredictionSquare.isOfficialUrl(uri)) {
                    _predictionAutoStarted = true;
                    _openPredictionQuestion(automatic: true);
                  }
                  if (url.startsWith('https://www.bilibili.com/h5/note-app')) {
                    controller
                      ..evaluateJavascript(
                        source: """
  document.querySelector('.finish-btn').addEventListener('click', function() {
      window.flutter_inappwebview.callHandler('finishButtonClicked');
  });
""",
                      )
                      ..evaluateJavascript(
                        source: """
  document.querySelector('.info-bar').addEventListener('click', function() {
      window.flutter_inappwebview.callHandler('infoBarClicked');
  });
""",
                      );
                  } else if (url.startsWith('https://live.bilibili.com')) {
                    controller.evaluateJavascript(
                      source: '''
                  document.styleSheets[0].insertRule('div.open-app-btn.bili-btn-warp {display:none;}', 0);
                  document.styleSheets[0].insertRule('#app__display-area > div.control-panel {display:none;}', 0);
                  ''',
                    );
                  }
                  // _webViewController?.evaluateJavascript(
                  //   source: '''
                  //     document.querySelector('#internationalHeader').remove();
                  //     document.querySelector('#message-navbar').remove();
                  //   ''',
                  // );
                },
                onDownloadStartRequest: Platform.isAndroid
                    ? (controller, request) {
                        showGlassDialog(
                          context: context,
                          builder: (context) {
                            String suggestedFilename = request.suggestedFilename
                                .toString();
                            final fileSize = request.contentLength.formatSize;
                            try {
                              suggestedFilename = Uri.decodeComponent(
                                suggestedFilename,
                              );
                            } catch (e) {
                              if (kDebugMode) debugPrint(e.toString());
                            }
                            return AlertDialog(
                              title: Text(
                                context.l10n.webDownloadFileConfirm(
                                  suggestedFilename,
                                ),
                                style: const TextStyle(fontSize: 18),
                              ),
                              content: SelectionText(request.url.toString()),
                              actions: [
                                TextButton(
                                  onPressed: Get.back,
                                  child: Text(
                                    context.l10n.commonCancel,
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .outline,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () {
                                    Get.back();
                                    PageUtils.launchURL(request.url.toString());
                                  },
                                  child: Text(
                                    context.l10n.webConfirmWithFileSize(
                                      fileSize,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        );
                        progress.value = 1;
                      }
                    : null,
                shouldInterceptAjaxRequest: (controller, ajaxRequest) async {
                  String url = ajaxRequest.url.toString();
                  if (url.startsWith('//api.bilibili.com/x/note/add') &&
                      widget.title != null) {
                    return ajaxRequest
                      ..data = ajaxRequest.data.toString().replaceFirst(
                        '&title=--&',
                        '&title=${widget.title}&',
                      );
                  }
                  return null;
                },
                shouldInterceptRequest: (controller, request) async {
                  String url = request.url.toString();
                  if (url.startsWith(
                    'https://passport.bilibili.com/x/passport-login/web',
                  )) {
                    progress.value = 1;
                    return WebResourceResponse();
                  }
                  return null;
                },
                shouldOverrideUrlLoading: (controller, navigationAction) async {
                  final url = navigationAction.request.url.toString();
                  // Official App links must reach the system instead of being
                  // consumed by this client's native Bilibili routes.
                  if (_isPredictionFlow &&
                      navigationAction.request.url?.scheme == 'bilibili') {
                    final current = await controller.getUrl().timeout(
                      const Duration(seconds: 5),
                      onTimeout: () => null,
                    );
                    if (current != null &&
                        isPredictionAppNavigation(
                          current: current,
                          destination: navigationAction.request.url!,
                        )) {
                      await _confirmPredictionExternalLink(url);
                      progress.value = 1;
                      return .CANCEL;
                    }
                  }
                  if (!_inApp) {
                    final hasMatch = await PiliScheme.routePush(
                      navigationAction.request.url?.uriValue ?? Uri(),
                      selfHandle: true,
                      off: _off,
                    );
                    // if (kDebugMode) debugPrint('webview: [$url], [$hasMatch]');
                    if (hasMatch) {
                      progress.value = 1;
                      return .CANCEL;
                    }
                  }
                  if (_prefixRegex.hasMatch(url)) {
                    if (context.mounted) {
                      final snackBar = SnackBar(
                        persist: false,
                        showCloseIcon: true,
                        content: Text(context.l10n.webExternalLinkConfirm),
                        action: SnackBarAction(
                          label: context.l10n.webOpen,
                          onPressed: () => PageUtils.launchURL(url),
                        ),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(snackBar);
                    }
                    progress.value = 1;
                    return .CANCEL;
                  }

                  return .ALLOW;
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
