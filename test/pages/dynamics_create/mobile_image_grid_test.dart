import 'package:ex_piliplus/utils/feed_back.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/pages/dynamics_create/mobile_images.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('three columns reorder, retry and delete individual photos', (
    tester,
  ) async {
    enableFeedback = false;
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final images = List.generate(
      3,
      (n) => FilePicModel(path: 'unavailable-$n'),
    );
    final first = images.first;
    PicModel? retried, removed;
    (int, int)? moved;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: ComposeImageGrid(
              images: images,
              limit: 3,
              add: () {},
              remove: (v) => removed = v,
              crop: (_) {},
              onMove: (a, b) => moved = (a, b),
              progress: {first: -1},
              retry: (v) => retried = v,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.add), findsNothing);
    final one = tester.getCenter(find.byKey(ObjectKey(first)));
    final two = tester.getCenter(find.byKey(ObjectKey(images[1])));
    expect(one.dy, two.dy);
    await tester.tap(find.byIcon(Icons.refresh));
    expect(retried, same(first));
    await tester.tap(find.byIcon(Icons.close).last);
    expect(removed, same(images.last));
    final gesture = await tester.startGesture(two);
    await tester.pump(const Duration(milliseconds: 650));
    await gesture.moveTo(one);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(moved, (1, 0));
  });
}
