import 'dart:io';

import 'package:ex_piliplus/common/widgets/image_viewer/desktop_image_clipboard.dart';
import 'package:ex_piliplus/common/widgets/image_viewer/gallery_viewer.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:ex_piliplus/common/widgets/image_viewer/viewer.dart';
import 'package:ex_piliplus/models/common/image_preview_type.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _DefaultsBox implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _GalleryClipboard extends DesktopImageClipboard {
  final files = <String>[];

  @override
  Future<bool> copy(
    ImageProvider provider,
    ImageConfiguration configuration, {
    required bool Function() isCurrent,
  }) async {
    files.add((provider as FileImage).file.path);
    return true;
  }
}

class _PngClipboard extends DesktopImageClipboard {
  Uint8List? data;

  @override
  bool writePng(Uint8List bytes) {
    data = bytes;
    return true;
  }
}

void main() {
  setUpAll(() => GStorage.setting = _DefaultsBox());
  tearDown(Get.reset);

  testWidgets('dynamic gallery pages with arrows and zooms with the wheel', (
    tester,
  ) async {
    await tester.pumpWidget(
      const GetMaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: GalleryViewer(
            quality: 100,
            scrollWheelZoom: true,
            sources: [
              SourceModel(
                sourceType: SourceType.fileImage,
                url: 'assets/images/logo/logo.png',
              ),
              SourceModel(
                sourceType: SourceType.fileImage,
                url: 'assets/images/logo/logo_2.png',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);

    final viewer = find.byType(Viewer).hitTestable();
    final transform = find.descendant(
      of: viewer,
      matching: find.byType(Transform),
    );
    expect(tester.widget<Transform>(transform).transform.entry(0, 0), 1);
    await tester.sendEventToBinding(
      PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: tester.getCenter(viewer),
        scrollDelta: const Offset(0, -60),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
    expect(
      tester.widget<Transform>(transform).transform.entry(0, 0),
      greaterThan(1),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'copy button, shortcut and context menu target the visible image',
    (
      tester,
    ) async {
      final sink = _GalleryClipboard();
      const first = 'assets/images/logo/logo.png';
      const next = 'assets/images/logo/logo_2.png';
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          navigatorObservers: [FlutterSmartDialog.observer],
          builder: FlutterSmartDialog.init(),
          home: Scaffold(
            body: GalleryViewer(
              quality: 100,
              clipboard: sink,
              scrollWheelZoom: true,
              sources: const [
                SourceModel(sourceType: SourceType.fileImage, url: first),
                SourceModel(sourceType: SourceType.fileImage, url: next),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('复制图片'));
      await tester.pumpAndSettle();
      expect(sink.files, [first]);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      expect(sink.files, [first]);
      final modifier = Platform.isMacOS
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft;
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(modifier);
      await tester.pumpAndSettle();
      expect(sink.files, [first, next]);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await tester.tapAt(
        const Offset(260, 220),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('复制图片'));
      await tester.pumpAndSettle();
      expect(sink.files, [first, next, next]);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('clipboard receives PNG pixels and ignores stale copies', (
    tester,
  ) async {
    final sink = _PngClipboard();
    await tester.runAsync(() async {
      final image = MemoryImage(
        await File('assets/images/logo/logo.png').readAsBytes(),
      );
      expect(
        await sink.copy(
          image,
          ImageConfiguration.empty,
          isCurrent: () => false,
        ),
        isFalse,
      );
      expect(sink.data, isNull);
      expect(
        await sink.copy(image, ImageConfiguration.empty, isCurrent: () => true),
        isTrue,
      );
      expect(sink.data!.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
    });
    expect(tester.takeException(), isNull);
  });
}
