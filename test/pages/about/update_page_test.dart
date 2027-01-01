import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/widgets/floating_notice.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/about/update_page.dart';
import 'package:yuri/utils/release_service.dart';

const _preview = YuriRelease(
  version: '2.0.0',
  codename: 'Gamemode ONE',
  isPreview: true,
  channel: 'dev',
);
const _package = ReleaseAsset(
  name: 'Yuri_macos_2.1.0.dmg',
  url: '',
  size: 200000000,
);
const _primary = ValueKey('update-primary');

Future<void> _show(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(390, 844),
  bool dark = false,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: Get.key,
      theme: dark ? ThemeData.dark() : ThemeData.light(),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('zh'),
      home: child,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  tearDown(Get.reset);
  testWidgets('preview, history and welcome do not offer downloads', (
    tester,
  ) async {
    const old = YuriRelease(
      version: '1.0.3',
      changelog: '# History\n- Fix',
      assets: [_package],
      canDownload: true,
    );
    await _show(
      tester,
      UpdatePage(
        release: _preview,
        welcome: true,
        historyLoader: () async => [_preview, old],
        detailsLoader: (r) async => r,
      ),
      size: const Size(320, 568),
    );
    expect(find.text('2.0.0 Gamemode ONE'), findsOneWidget);
    expect(find.text('版本预览'), findsOneWidget);
    expect(find.text('你好，Yuri'), findsOneWidget);
    expect(find.text('下载更新'), findsNothing);
    await tester.tap(find.byTooltip('版本历史'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.0.3'));
    await tester.pumpAndSettle();
    expect(find.text('History'), findsOneWidget);
    expect(find.text('下载更新'), findsNothing);
    await tester.tap(find.byKey(_primary));
    await tester.pumpAndSettle();
    expect(find.text('你好，Yuri'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final size in [const Size(390, 844), const Size(946, 626)]) {
    testWidgets('action stays fixed during long release scroll: $size', (
      tester,
    ) async {
      var downloads = 0;
      final release = YuriRelease(
        version: '2.1.0',
        assets: const [_package],
        canDownload: true,
        changelog:
            '# Features\n${List.filled(80, "- Feature **bold**").join("\n")}',
      );
      await _show(
        tester,
        UpdatePage(
          release: release,
          download: (release, asset) async {
            expect(asset, same(_package));
            downloads++;
            return false;
          },
        ),
        size: size,
        dark: size.width > 720,
      );
      final button = find.byKey(_primary);
      final before = tester.getCenter(button);
      expect(find.text('200.0 MB'), findsOneWidget);
      expect(find.text('下载更新'), findsOneWidget);
      expect(
        find.byType(VerticalDivider),
        size.width >= 720 ? findsOneWidget : findsNothing,
      );
      await tester.drag(
        find.byKey(const ValueKey('update-notes-scroll')),
        const Offset(0, -420),
      );
      await tester.pumpAndSettle();
      expect(tester.getCenter(button), before);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(downloads, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'dark glass on white stays legible; top-right tap opens preview',
    (tester) async {
      await _show(
        tester,
        const Scaffold(backgroundColor: Colors.white),
        size: const Size(1280, 850),
        dark: true,
      );
      await showUpdateNotice(_preview);
      await tester.pump();
      final notice = find.byType(FloatingNotice);
      final bounds = tester.getRect(notice);
      expect(bounds.top, 16);
      expect(bounds.right, 1264);
      final pane = tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: notice,
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((box) => box.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.gradient != null);
      final text = tester
          .widget<Text>(find.text('版本预览'))
          .style!
          .color!
          .computeLuminance();
      for (final color in pane.gradient!.colors) {
        final bg = Color.alphaBlend(color, Colors.white).computeLuminance();
        expect((text + .05) / (bg + .05), greaterThanOrEqualTo(4.5));
      }
      await tester.tap(find.text('版本预览'));
      await tester.pumpAndSettle();
      expect(notice, findsNothing);
      expect(find.byType(UpdatePage), findsOneWidget);
      expect(find.byType(VerticalDivider), findsOneWidget);
      await tester.tap(find.byKey(_primary));
      await tester.pumpAndSettle();
      expect(find.byType(UpdatePage), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
