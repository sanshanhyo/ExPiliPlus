import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/widgets/video_card/studio_video_template.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/studio/studio_editor.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/settings_import.dart';

void main() {
  late Box<dynamic> box;
  setUp(() async {
    box = await Hive.openBox<dynamic>('studio-pin', bytes: Uint8List(0));
    GStorage.setting = box;
    StudioLayout.attach(box, mobile: true);
  });
  tearDown(() async {
    StudioLayout.attach(box, mobile: false);
    await box.close();
  });
  test(
    'legacy pins migrate across named and parked layouts exactly once',
    () async {
      final initial = const StudioLayout().withTree(
        StudioGroup(
          horizontal: false,
          children: [
            'header',
            StudioGroup(horizontal: true, children: const ['lua:dice', 'gap']),
            'feed',
          ],
        ),
      );
      final profiles = StudioProfiles.initial(initial).add('B', copy: false);
      await StudioBook(profiles, profiles).link(false).save();
      await StudioLayout.migrateHomePins(['dice', 'cinema']);
      await StudioLayout.migrateHomePins(['dice', 'cinema']);
      for (final library in [
        StudioLayout.book.separate().primary,
        StudioLayout.book.separate().horizontal!,
      ]) {
        expect(library.active.items(.home), [
          'header',
          'lua:dice',
          'lua:cinema',
          'feed',
        ]);
        final old = library.layouts.values.first;
        expect(old.tree(.home).enclosing('lua:dice')!.horizontal, isTrue);
        expect(old.items(.home)!.where((s) => s == 'lua:dice'), hasLength(1));
      }
      await StudioLayout.profiles.active.reset(.home).save();
      final imported = SettingsImportPlan.parse(
        {box.name: Map<String, dynamic>.from(box.toMap())},
        settingsKey: box.name,
        videoKey: 'video',
      );
      await box.putAll(imported.settings!);
      StudioLayout.attach(box, mobile: true);
      expect(StudioLayout.profiles.active.items(.home), isNull);
    },
  );

  testWidgets('split list keeps the remove action once along the outer edge', (
    tester,
  ) async {
    await const StudioLayout().withItems(.card, [
      'title',
      'cover',
      'author',
    ]).save();
    var removed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              height: 100,
              child: Builder(
                builder: (context) {
                  final template = StudioVideoTemplate.of(context);
                  return Row(
                    children: template.pair(
                      const SizedBox(
                        width: 100,
                        height: 70,
                        child: Text('cover'),
                      ),
                      Expanded(
                        child: Stack(
                          children: [
                            template.metadata(
                              context,
                              title: const Text('title'),
                              author: 'author',
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () => removed++,
                              ),
                            ),
                          ],
                        ),
                      ),
                      gap: const SizedBox(width: 10),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    final cover = tester.getCenter(find.text('cover')).dx;
    expect(tester.getCenter(find.text('title')).dx, lessThan(cover));
    expect(tester.getCenter(find.text('author')).dx, greaterThan(cover));
    expect(find.byIcon(Icons.clear), findsOneWidget);
    await tester.tap(find.byIcon(Icons.clear));
    expect(removed, 1);
    expect(tester.takeException(), isNull);
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '$platform card preview follows real default and split list layout',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        Future<void> open(String key) async {
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey(key),
              theme: ThemeData(platform: platform),
              locale: const Locale('zh'),
              localizationsDelegates: appLocalizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(
                body: StudioEditor(initialArea: StudioArea.card),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        Finder piece(String id) => find.byKey(ValueKey('studio-piece-$id'));
        Offset center(String id) => tester.getCenter(piece(id));
        await open('default');
        expect(center('stats').dy, closeTo(center('date').dy, .1));
        expect(center('author').dy, greaterThan(center('stats').dy));
        await tester.tap(find.byKey(const ValueKey('studio-card-list')));
        await tester.pumpAndSettle();
        expect(center('author').dy, closeTo(center('date').dy, .1));
        expect(center('cover').dx, lessThan(center('title').dx));
        await const StudioLayout().withItems(.card, [
          'title',
          'cover',
          'date',
          'stats',
        ]).save();
        await open('split');
        expect(center('title').dy, lessThan(center('cover').dy));
        expect(center('stats').dy, greaterThan(center('cover').dy));
        await tester.tap(find.byKey(const ValueKey('studio-card-list')));
        await tester.pumpAndSettle();
        expect(center('title').dx, lessThan(center('cover').dx));
        expect(center('stats').dx, greaterThan(center('cover').dx));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
