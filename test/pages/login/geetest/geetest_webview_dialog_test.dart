import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/login/geetest/geetest_webview_dialog.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _WebViewPlatform extends InAppWebViewPlatform {
  final views = <_WebView>[];

  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) {
    final view = _WebView(params);
    views.add(view);
    return view;
  }
}

class _Controller extends PlatformInAppWebViewController {
  _Controller()
    : super.implementation(
        const PlatformInAppWebViewControllerCreationParams(id: 'captcha'),
      );

  final handlers = <String, JavaScriptHandlerCallback>{};

  @override
  void addJavaScriptHandler({
    required String handlerName,
    required JavaScriptHandlerCallback callback,
  }) => handlers[handlerName] = callback;
}

class _WebView extends PlatformInAppWebViewWidget {
  _WebView(super.params) : super.implementation();

  final controller = _Controller();
  bool created = false;

  @override
  Widget build(BuildContext context) {
    if (!created) {
      created = true;
      params.onWebViewCreated?.call(controllerFromPlatform(controller));
    }
    return const SizedBox.expand();
  }

  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      params.controllerFromPlatform!(controller) as T;

  @override
  void dispose() {}
}

Future<void> _open(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const GeetestWebviewDialog('gt', 'challenge'),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  late _WebViewPlatform platform;
  setUp(() {
    platform = _WebViewPlatform();
    InAppWebViewPlatform.instance = platform;
  });

  testWidgets(
    'load timeout exposes retry and old callbacks cannot close retry',
    (
      tester,
    ) async {
      await _open(tester);
      final old = platform.views.last.controller;
      await tester.pump(const Duration(seconds: 31));
      expect(find.text('Verification failed to load'), findsOneWidget);
      await tester.tap(find.text('Tap to retry'));
      await tester.pump();
      expect(find.byType(InAppWebView), findsOneWidget);
      old.handlers['close']!([]);
      old.handlers['success']!([
        {'geetest_validate': 'old'},
      ]);
      await tester.pump();
      expect(find.byType(GeetestWebviewDialog), findsOneWidget);
      platform.views.last.controller.handlers['ready']!([]);
      await tester.pump(const Duration(seconds: 31));
      expect(find.text('Verification failed to load'), findsNothing);
      platform.views.last.controller.handlers['close']!([]);
      await tester.pumpAndSettle();
      expect(find.byType(GeetestWebviewDialog), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'SDK failure is visible and callbacks after dismiss are ignored',
    (
      tester,
    ) async {
      await _open(tester);
      final controller = platform.views.last.controller;
      controller.handlers['error']!(['failure']);
      await tester.pump();
      expect(find.text('Verification failed to load'), findsOneWidget);
      await tester.tap(find.text('Close'));
      controller.handlers['success']!([
        {'geetest_validate': 'late'},
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('back dismissal ignores callbacks during the reverse animation', (
    tester,
  ) async {
    await _open(tester);
    final controller = platform.views.last.controller;
    Navigator.of(tester.element(find.byType(GeetestWebviewDialog))).pop();
    // The State is still mounted while the closing route animates.
    controller.handlers['close']!([]);
    controller.handlers['success']!([
      {'geetest_validate': 'late'},
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    expect(find.byType(GeetestWebviewDialog), findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
