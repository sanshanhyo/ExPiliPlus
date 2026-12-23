import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/fav/fav_folder/list.dart';
import 'package:ex_piliplus/pages/fav/video/widgets/library_folder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final layout in LibraryLayout.values) {
    testWidgets('favorite folders at large text size in ${layout.name}', (
      tester,
    ) async {
      int? tapped;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: MediaQuery(
                  data: const MediaQueryData(
                    textScaler: TextScaler.linear(1.7),
                  ),
                  child: CustomScrollView(
                    slivers: [
                      LibrarySliver(
                        layout: layout,
                        itemCount: 2,
                        itemBuilder: (_, i) => LibraryFolder(
                          item: FavFolderInfo(
                            id: i,
                            attr: i,
                            title: '很长很长的收藏夹名称用于测试省略号$i',
                            mediaCount: i + 10000,
                            intro: '一行简介',
                          ),
                          layout: layout,
                          heroTag: 'folder-$i',
                          onTap: () => tapped = i,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(Hero), findsNWidgets(2));
      expect(find.text('公开'), findsOneWidget);
      expect(find.text('私密'), findsOneWidget);
      expect(find.text('10001'), findsOneWidget);
      final first = tester.getCenter(find.byType(Hero).first);
      final last = tester.getCenter(find.byType(Hero).last);
      expect(first.dy == last.dy, layout == LibraryLayout.grid);
      await tester.tapAt(last);
      expect(tapped, 1);
    });
  }
}
