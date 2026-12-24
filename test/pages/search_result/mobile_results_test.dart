import 'dart:typed_data';

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/search/search_type.dart';
import 'package:ex_piliplus/models/common/search/user_search_type.dart';
import 'package:ex_piliplus/pages/search_panel/user/controller.dart';
import 'package:ex_piliplus/pages/search_result/controller.dart';
import 'package:ex_piliplus/pages/search_result/mobile_filters.dart';
import 'package:ex_piliplus/pages/search_result/mobile_results.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

Widget frame(Widget body) => MaterialApp(
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: SizedBox(width: 320, child: body),
);

class _Users extends SearchUserController {
  _Users() : super(keyword: 'abc', searchType: .bili_user, tag: 'fixture') {
    userType = UserType.all.obs;
    userOrderType = UserOrderType.def.obs;
  }
  int calls = 0;
  @override
  Future<void> onReload() async {
    calls++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox(
      'results-settings',
      bytes: Uint8List(0),
    );
    GStorage.historyWord = await Hive.openBox(
      'results-history',
      bytes: Uint8List(0),
    );
    await GStorage.setting.putAll({
      SettingBoxKey.searchSuggestion: false,
      SettingBoxKey.recordSearchHistory: true,
    });
  });
  setUp(() => Get.testMode = true);
  tearDown(Get.reset);
  tearDownAll(Hive.close);
  testWidgets(
    'Edit is cancellable and submit keeps category without stacking routes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(340, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final tags = <String, String>{};
      await tester.pumpWidget(
        frame(
          MobileSearchResults(
            keyword: 'one',
            initialCategory: SearchType.bili_user,
            panelBuilder: (category, keyword, tag, {required desktop}) {
              tags[keyword] = tag;
              return Center(child: Text('$keyword ${category.name}'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('one bili_user'), findsOneWidget);
      final field = find.byType(TextField);
      await tester.tap(field);
      await tester.enterText(field, 'discard');
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, 'one');
      expect(find.text('one bili_user'), findsOneWidget);
      await tester.enterText(field, 'two');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('two bili_user'), findsOneWidget);
      expect(
        Get.isRegistered<SearchResultController>(tag: tags['one']),
        isFalse,
      );
      expect(GStorage.historyWord.get('cacheList'), ['two']);
      await tester.tap(find.text('Articles'));
      await tester.pumpAndSettle();
      expect(find.text('two article'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Cancelling the filter draft is inert and confirm only requests once',
    (tester) async {
      final users = _Users();
      await tester.pumpWidget(
        frame(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showMobileResultFilters(context, users),
                child: const Text('filters'),
              ),
            ),
          ),
        ),
      );
      final l = AppLocalizations.of(tester.element(find.text('filters')));
      for (final apply in [false, true]) {
        await tester.tap(find.text('filters'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(UserType.up.localizedLabel(l)));
        await tester.pumpAndSettle();
        expect(users.userType!.value, UserType.all);
        await tester.tap(
          find.byIcon(apply ? Icons.check_rounded : Icons.close_rounded),
        );
        await tester.pumpAndSettle();
        expect(users.calls, apply ? 1 : 0);
        expect(users.userType!.value, apply ? UserType.up : UserType.all);
      }
      expect(tester.takeException(), isNull);
    },
  );
}
