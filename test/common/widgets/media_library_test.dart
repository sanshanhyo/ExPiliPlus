import 'dart:typed_data';

import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/utils/settings_import_schema.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Shelf extends StatefulWidget {
  const _Shelf(this.name, {super.key});
  final String name;
  @override
  State<_Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<_Shelf> with LibraryLayoutMixin<_Shelf> {
  @override
  String get libraryKey => widget.name;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: LibraryAppBar(
      title: Text(widget.name),
      actions: [libraryLayoutButton()],
    ),
    body: CustomScrollView(
      slivers: [
        LibrarySliver(
          layout: libraryLayout,
          itemCount: 6,
          itemBuilder: (context, index) => LibraryItem(
            layout: libraryLayout,
            title: Text('Item $index ' * 8),
            subtitle: const Text('Subtitle'),
            detail: const Text('Duration'),
            cover: const ColoredBox(color: Colors.blue),
            trailing: IconButton(
              icon: const Icon(Icons.more_horiz),
              onPressed: () {},
            ),
          ),
        ),
      ],
    ),
  );
}

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox<dynamic>(
      'library-preferences',
      bytes: Uint8List(0),
    );
  });
  tearDownAll(() => GStorage.setting.close());
  test(
    'layout imports reject invalid modes and tolerate missing preferences',
    () {
      SettingsImportSchema.validateSettings({
        SettingBoxKey.mobileLibraryLayouts: {
          'fav': 'grid',
          'subDetail': 'list',
          'history': 'compact',
        },
      });
      expect(
        () => SettingsImportSchema.validateSettings({
          SettingBoxKey.mobileLibraryLayouts: {'fav': 'x'},
        }),
        throwsFormatException,
      );
      expect(
        LibraryLayout.resolve(null, 'fav', LibraryLayout.grid),
        LibraryLayout.grid,
      );
      expect(
        LibraryLayout.resolve({'fav': 'x'}, 'fav', LibraryLayout.grid),
        LibraryLayout.grid,
      );
    },
  );
  testWidgets(
    'views switch independently and survive re-entry on a narrow phone',
    (tester) async {
      tester.view.physicalSize = const Size(320, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Future<void> show(String key) async {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData.fromView(tester.view)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: _Shelf(key, key: ValueKey(key)),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show('subscription');
      final first = tester.getSize(
        find
            .byWidgetPredicate((w) => w is ColoredBox && w.color == Colors.blue)
            .first,
      );
      await tester.tap(find.byTooltip('Layout'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grid'));
      await tester.pumpAndSettle();
      expect(find.byType(SliverGrid), findsOneWidget);
      expect(tester.takeException(), isNull);
      await show('history');
      expect(find.byType(SliverGrid), findsNothing);
      tester
          .state<_ShelfState>(find.byType(_Shelf))
          .setLibraryLayout(LibraryLayout.compact);
      await tester.pumpAndSettle();
      expect(
        tester
            .getSize(
              find
                  .byWidgetPredicate(
                    (w) => w is ColoredBox && w.color == Colors.blue,
                  )
                  .first,
            )
            .width,
        lessThan(first.width),
      );
      await show('subscription');
      expect(find.byType(SliverGrid), findsOneWidget);
      expect(GStorage.setting.get(SettingBoxKey.mobileLibraryLayouts), {
        'history': 'compact',
        'subscription': 'grid',
      });
      expect(tester.takeException(), isNull);
    },
  );
}
