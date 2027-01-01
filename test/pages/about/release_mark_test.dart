import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/assets.dart';
import 'package:yuri/pages/about/update_page.dart';
import 'package:yuri/utils/release_service.dart';

void main() {
  Future<void> render(
    WidgetTester tester,
    YuriRelease release, {
    Brightness brightness = Brightness.light,
    Color seed = const Color(0xff7553bf),
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        themeAnimationDuration: Duration.zero,
        theme: ThemeData(colorSchemeSeed: seed, brightness: brightness),
        home: Center(child: ReleaseMark(release: release, size: 152)),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final (version, asset) in [
    ('1.0.3', Assets.exPiliPlusMark),
    ('2.0.1', Assets.gamemodeOneMark),
  ]) {
    testWidgets('series $version follows theme and preserves its art', (
      tester,
    ) async {
      final release = YuriRelease(version: version);
      ColorFilter current() =>
          tester.widget<ColorFiltered>(find.byType(ColorFiltered)).colorFilter;
      await render(tester, release);
      final image = tester.widget<Image>(find.byType(Image));
      final source = (image.image as ResizeImage).imageProvider as AssetImage;
      expect(source.assetName, asset);
      final light = current();
      await render(tester, release, brightness: Brightness.dark);
      final dark = current();
      expect(dark, isNot(light));
      await render(
        tester,
        release,
        brightness: Brightness.dark,
        seed: const Color(0xff008251),
      );
      expect(current(), isNot(dark));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('new series fall back to numbers and remote art wins', (
    tester,
  ) async {
    await render(tester, const YuriRelease(version: '2.10.0'));
    expect(find.text('2.10'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    final bytes = await tester.runAsync(
      () => rootBundle.load(Assets.gamemodeOneMark),
    );
    await render(
      tester,
      YuriRelease(version: '2.0.4', iconBytes: bytes!.buffer.asUint8List()),
    );
    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as ResizeImage).imageProvider, isA<MemoryImage>());
    expect(find.byType(ColorFiltered), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
