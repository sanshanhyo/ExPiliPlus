import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/user/info.dart';
import 'package:yuri/models/common/account_type.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/pages/setting/slide_color_picker.dart';
import 'package:yuri/pages/video/controller.dart';
import 'package:yuri/pages/video/send_danmaku/submission.dart';
import 'package:yuri/pages/video/widgets/desktop_danmaku_bar.dart';
import 'package:yuri/plugin/pl_player/controller.dart';
import 'package:yuri/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _ProfileBox extends Fake implements Box<UserInfoData> {
  UserInfoData? profile;

  @override
  UserInfoData? get(dynamic key, {UserInfoData? defaultValue}) =>
      profile ?? defaultValue;
}

class _Login extends Fake implements LoginAccount {
  @override
  bool get isLogin => true;
  @override
  int get mid => 101;
}

class _Player extends Fake implements PlPlayerController {
  @override
  void holdDesktopControls(Object owner, bool held) {}

  @override
  final enableShowDanmakuAdaptive = true.obs;
}

class _Video extends Fake implements VideoDetailController {
  @override
  final plPlayerController = _Player();

  @override
  final savedDanmaku = RxnString();

  @override
  final desktopDanmakuSending = false.obs;

  @override
  VideoDanmakuStyle? dmConfig;
}

Widget _app(_Video controller, {bool overlay = false}) => GetMaterialApp(
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: Align(
      alignment: Alignment.bottomRight,
      child: SizedBox(
        width: 260,
        child: DesktopDanmakuBar(
          controller: controller,
          overlay: overlay,
          onOpenSettings: () {},
        ),
      ),
    ),
  ),
);

void main() {
  final profiles = _ProfileBox();
  setUpAll(() => GStorage.userInfo = profiles);
  tearDown(() {
    profiles.profile = null;
    Get.reset();
  });

  testWidgets('the danmaku field has no fill or border when focused', (
    tester,
  ) async {
    final controller = _Video();
    await tester.pumpWidget(_app(controller));
    final input = find.byType(TextField);
    await tester.enterText(input, 'Draft');
    await tester.pump();

    final field = tester.widget<TextField>(input);
    expect(field.focusNode?.hasFocus, isTrue);
    expect(field.textAlignVertical, TextAlignVertical.center);
    expect(field.decoration?.filled, isFalse);
    expect(field.decoration?.enabledBorder, InputBorder.none);
    expect(field.decoration?.focusedBorder, InputBorder.none);
    expect(controller.savedDanmaku.value, 'Draft');
  });

  testWidgets('fullscreen danmaku input remains transparent while editing', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_Video(), overlay: true));
    final input = find.byType(TextField);
    await tester.enterText(input, 'Draft');
    await tester.pump();
    final decoration = tester.widget<TextField>(input).decoration!;
    expect(decoration.filled, isFalse);
    expect(decoration.fillColor, Colors.transparent);
    expect(decoration.hoverColor, Colors.transparent);
    expect(decoration.focusColor, Colors.transparent);
  });

  testWidgets('the style panel stays inside a small window at the bottom', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 320);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final controller = _Video();
    await tester.pumpWidget(_app(controller));
    final anchor = find.byIcon(Icons.text_format_rounded);
    await tester.tap(anchor);
    await tester.pumpAndSettle();

    final sizeLabel = find.text('Danmaku size');
    final colorLabel = find.text('Danmaku color');
    final panel = find
        .ancestor(of: sizeLabel, matching: find.byType(Material))
        .first;
    final bounds = tester.getRect(panel);
    expect(bounds.left, greaterThanOrEqualTo(8));
    expect(bounds.right, lessThanOrEqualTo(312));
    expect(bounds.bottom, lessThan(tester.getTopLeft(anchor).dy));
    expect(
      tester.getCenter(find.text('Scrolling')).dy,
      tester.getCenter(find.text('Top')).dy,
    );
    expect(
      tester.getCenter(sizeLabel).dy,
      tester.getCenter(find.text('Small')).dy,
    );
    expect(
      tester.getCenter(colorLabel).dy,
      tester.getCenter(find.byTooltip('Choose a color')).dy,
    );
    expect(find.byTooltip('Colored'), findsNothing);

    await tester.tap(find.text('Bottom'));
    await tester.pump();
    await tester.tap(find.text('Small'));
    await tester.pump();
    await tester.tap(find.byTooltip('#FE0302'));
    await tester.pump();
    expect(controller.dmConfig, (
      mode: 4,
      fontSize: 18,
      color: const Color(0xFFFE0302),
    ));
    expect(find.text('Bottom'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(sizeLabel, findsNothing);
  });

  testWidgets(
    'VIP multicolor and the existing picker save the selected color',
    (
      tester,
    ) async {
      final previous = Accounts.main;
      Accounts.accountMode[AccountType.main.index] = _Login();
      addTearDown(
        () => Accounts.accountMode[AccountType.main.index] = previous,
      );
      profiles.profile = UserInfoData(mid: 101, vipStatus: 1);
      final controller = _Video();
      await tester.pumpWidget(_app(controller));
      await tester.tap(find.byIcon(Icons.text_format_rounded));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Colored'));
      await tester.pump();
      expect(controller.dmConfig?.color, Colors.transparent);

      await tester.tap(find.byTooltip('Choose a color'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(SlideColorPicker),
          matching: find.byType(TextField),
        ),
        '44AAEE',
      );
      await tester.pump();
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(controller.dmConfig?.color, const Color(0xFF44AAEE));
      expect(find.text('Danmaku size'), findsOneWidget);
    },
  );
}
