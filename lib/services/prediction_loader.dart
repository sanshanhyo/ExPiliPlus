import 'dart:async';
import 'dart:io';

import 'package:ex_piliplus/http/browser_ua.dart';
import 'package:ex_piliplus/models/prediction/prediction_snapshot.dart';
import 'package:ex_piliplus/utils/prediction_square.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Reads only the content rendered by the public activity page.
class PredictionLoader {
  PredictionLoader({this.webViewEnvironment});
  final WebViewEnvironment? webViewEnvironment;
  HeadlessInAppWebView? _webview;
  InAppWebViewController? _controller;
  PredictionSnapshot? _snapshot;
  int _generation = 0;

  Future<void> dispose() async {
    _generation++;
    final webview = _webview;
    _webview = null;
    _controller = null;
    _snapshot = null;
    if (webview != null) {
      try {
        await webview.dispose().timeout(const Duration(seconds: 5));
      } catch (_) {
        // Cleanup is bounded even if the platform WebView stops responding.
      }
    }
  }

  static const scrollMoreScript = r'''
(() => {
  const last = Array.from(document.querySelectorAll('.ps-card, .td-card')).pop();
  if (!last) return false;
  for (let el = last.parentElement; el; el = el.parentElement) {
    const style = getComputedStyle(el);
    if (['auto', 'scroll'].includes(style.overflowY) && el.scrollHeight > el.clientHeight) {
      el.scrollTop = el.scrollHeight;
      el.dispatchEvent(new Event('scroll'));
      return true;
    }
  }
  last.scrollIntoView({block: 'end'});
  return true;
})()
''';

  Future<PredictionSnapshot> loadMore() async {
    final controller = _controller;
    final previous = _snapshot;
    final webview = _webview;
    if (controller == null || previous == null || webview == null) {
      throw StateError('Prediction page is closed');
    }
    if (!previous.hasMore) return previous;
    await controller
        .evaluateJavascript(source: scrollMoreScript)
        .timeout(const Duration(seconds: 5));
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    do {
      if (_webview != webview) throw StateError('Prediction page is closed');
      final result = await controller
          .evaluateJavascript(source: readPageScript)
          .timeout(const Duration(seconds: 5));
      final next = PredictionSnapshot.fromPageResult(result);
      if (next != null) {
        final merged = previous.merge(next);
        if (merged.items.length > previous.items.length || !merged.hasMore) {
          _snapshot = merged;
          return merged;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    } while (DateTime.now().isBefore(deadline));
    throw TimeoutException('More public prediction content unavailable');
  }

  static const readPageScript = r'''
(() => ({
  title: document.querySelector('.td-navbar__title')?.textContent?.trim() || document.title,
  hasMore: !document.querySelector('.ps-loadmore--end'),
  items: Array.from(document.querySelectorAll('.ps-card, .td-card')).map(card => ({
    title: card.querySelector('.ps-card__title, .td-card__title')?.textContent?.trim(),
    status: card.querySelector('.ps-card__badge, .td-card__badge')?.textContent?.trim(),
    metadata: card.querySelector('.ps-card__deadline, .td-card__meta > span:last-child')?.textContent?.trim(),
    hasMoreOptions: !!card.querySelector('.ps-card__more, .td-card__more'),
    options: Array.from(card.querySelectorAll('.ps-opt, .td-opt')).map(option => ({
      label: option.querySelector('.ps-opt__label, .td-opt__label')?.textContent?.trim(),
      percent: option.querySelector('.ps-opt__percent, .td-opt__percent')?.textContent?.trim(),
      isCorrect: option.innerText.includes('正确答案')
    }))
  }))
}))()
''';

  Future<PredictionSnapshot> load(Uri source) async {
    if (!PredictionSquare.isOfficialUrl(source)) {
      throw const FormatException('Unknown prediction page');
    }
    if (Platform.isLinux) throw UnsupportedError('Headless WebView');
    final generation = _generation + 1;
    await dispose();
    if (_generation != generation) {
      throw StateError('Prediction page is closed');
    }
    final ready = Completer<InAppWebViewController>();
    final webview = HeadlessInAppWebView(
      webViewEnvironment: webViewEnvironment,
      initialUrlRequest: URLRequest(url: WebUri.uri(source)),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        userAgent: BrowserUa.mob,
      ),
      onWebViewCreated: (controller) {
        if (!ready.isCompleted) ready.complete(controller);
      },
    );
    _webview = webview;
    try {
      await webview.run().timeout(const Duration(seconds: 15));
      final controller = await ready.future.timeout(
        const Duration(seconds: 15),
      );
      if (_webview != webview) throw StateError('Prediction page is closed');
      _controller = controller;
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (DateTime.now().isBefore(deadline)) {
        if (_webview != webview) throw StateError('Prediction page is closed');
        final result = await controller
            .evaluateJavascript(source: readPageScript)
            .timeout(const Duration(seconds: 5));
        final snapshot = PredictionSnapshot.fromPageResult(result);
        if (snapshot != null) {
          _snapshot = snapshot;
          return snapshot;
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      throw TimeoutException('Public prediction content unavailable');
    } catch (_) {
      if (_webview == webview) await dispose();
      rethrow;
    }
  }
}
