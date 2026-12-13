import 'package:ex_piliplus/common/widgets/image_viewer/gallery_viewer.dart';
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

void main() {
  setUpAll(() => GStorage.setting = _DefaultsBox());
  tearDown(Get.reset);

  testWidgets('dynamic gallery pages with arrows and zooms with the wheel', (
    tester,
  ) async {
    await tester.pumpWidget(
      const GetMaterialApp(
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
}
