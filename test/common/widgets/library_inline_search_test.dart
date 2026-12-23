import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/common/search/common_search_controller.dart';
import 'package:ex_piliplus/pages/common/search/common_search_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class _Shelf extends StatefulWidget {
  const _Shelf();
  @override
  State<_Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<_Shelf> with LibraryLayoutMixin<_Shelf> {
  @override
  String get libraryKey => 'test';
  @override
  Widget build(BuildContext context) => wrapLibrarySearch(
    Scaffold(
      appBar: LibraryAppBar(
        title: const Text('Shelf'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () => showLibrarySearch(const _Query()),
          ),
        ],
      ),
      body: ListView.builder(
        itemExtent: 80,
        itemCount: 100,
        itemBuilder: (_, i) => Text('entry $i'),
      ),
    ),
  );
}

class _Query extends StatefulWidget {
  const _Query();
  @override
  State<_Query> createState() => _QueryState();
}

class _Controller extends CommonSearchController<List<String>, String> {
  @override
  Future<LoadingState<List<String>>> customGetData() async =>
      Success(['Result ${editController.text}']);
}

class _QueryState extends CommonSearchPageState<_Query, List<String>, String> {
  @override
  late final _Controller controller = ownSearch(_Controller(), tag: 'inline');
  @override
  Widget buildList(List<String> list) =>
      SliverToBoxAdapter(child: Text(list.first));
}

void main() {
  testWidgets(
    'embedded search keeps the same route and scroll offset, clears and closes',
    (tester) async {
      Get.testMode = true;
      addTearDown(Get.reset);
      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('en'),
          home: _Shelf(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -360));
      await tester.pumpAndSettle();
      final pos = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      final y = pos.pixels;
      expect(y, greaterThan(0));
      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );
      expect(
        Navigator.of(tester.element(find.byType(TextField))).canPop(),
        isFalse,
      );
      await tester.enterText(find.byType(TextField), 'coffee');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('Result coffee'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.cancel_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Result coffee'), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(pos.pixels, y);
      expect(Get.isRegistered<_Controller>(tag: 'inline'), isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
