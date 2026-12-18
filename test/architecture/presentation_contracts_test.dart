import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/dynamic/dynamics_type.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/pages/dynamics_tab/controller.dart';
import 'package:ex_piliplus/pages/save_panel/view.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class _Tab extends DynamicsTabController {
  _Tab({
    required super.dynamicsType,
    required super.bannedMids,
    required super.clearUnread,
    required super.hostMid,
  });

  final queries = <(int?, Set<int>)>[];

  @override
  Future<LoadingState<DynamicsDataModel>> customGetData() async {
    queries.add((hostMid?.call(), bannedMids()));
    return Success(DynamicsDataModel.fromJson({'items': <dynamic>[]}));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'tab refresh reads current filters and only the mixed feed clears unread',
    () async {
      var author = 1;
      var blocked = {2};
      var clears = 0;
      _Tab tab(DynamicsTabType type) => _Tab(
        dynamicsType: type,
        bannedMids: () => blocked,
        hostMid: () => author,
        clearUnread: () => clears++,
      );
      final mixed = tab(.all);
      final single = tab(.up);
      addTearDown(mixed.onClose);
      addTearDown(single.onClose);
      await mixed.onRefresh();
      await single.onRefresh();
      expect(clears, 1);
      author = 3;
      blocked = {4};
      await single.onRefresh();
      expect(single.queries.last.$1, 3);
      expect(single.queries.last.$2, {4});
      expect(clears, 1);
    },
  );

  testWidgets('save panel renders caller content without activating it', (
    tester,
  ) async {
    addTearDown(Get.reset);
    await tester.pumpWidget(
      const GetMaterialApp(
        locale: Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: Scaffold(body: Text('source')),
      ),
    );
    var tapped = false;
    SavePanel.show(
      item: ReplyInfo(id: Int64.ONE, type: Int64.ONE, oid: Int64(123)),
      content: GestureDetector(
        onTap: () => tapped = true,
        child: const Text('shared preview'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('shared preview'), findsOneWidget);
    await tester.tap(find.text('shared preview'), warnIfMissed: false);
    expect(tapped, isFalse);
    Get.key.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('source'), findsOneWidget);
  });
}
