import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_video_metadata.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _firstBvid = 'BV17x411w7KC';
const _firstAid = 117762903049360;
const _secondBvid = 'BV1dCCnz1Ea2';
const _secondAid = 456789;
const _metadataKey = ValueKey('video statistics');
const _statsLabel = '28.4万播放  ·  275弹幕  ·  202人正在看';

Widget _app({
  String bvid = _firstBvid,
  int aid = _firstAid,
  double width = 820,
  double scale = 1,
}) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: Scaffold(
    body: Center(
      child: SizedBox(
        width: width,
        child: DesktopVideoMetadata(
          key: _metadataKey,
          bvid: bvid,
          aid: aid,
          statistics: const Text(_statsLabel),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'right aligns colored links without hover decoration or a tooltip',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      final bv = find.text(_firstBvid);
      final av = find.text('av$_firstAid');
      final metadata = tester.getRect(find.byKey(_metadataKey));
      final stats = tester.getRect(find.text(_statsLabel));
      expect(tester.getCenter(bv).dy, closeTo(stats.center.dy, 1));
      expect(tester.getCenter(av).dy, closeTo(stats.center.dy, 1));
      expect(tester.getTopLeft(bv).dx, greaterThan(stats.left + 320));
      expect(tester.getTopRight(av).dx, closeTo(metadata.right - 4, 1));

      final bvContext = tester.element(bv);
      expect(
        DefaultTextStyle.of(bvContext).style.color,
        ColorScheme.of(bvContext).primary,
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(bv));
      await tester.pump(const Duration(seconds: 1));
      expect(
        DefaultTextStyle.of(bvContext).style.decoration,
        TextDecoration.none,
      );
      expect(find.byTooltip('Copy $_firstBvid'), findsNothing);
      expect(find.bySemanticsLabel('Copy $_firstBvid'), findsOneWidget);
      final button = tester.widget<TextButton>(
        find.ancestor(of: bv, matching: find.byType(TextButton)),
      );
      expect(
        button.style!.overlayColor!.resolve({WidgetState.hovered}),
        Colors.transparent,
      );
      expect(
        button.style!.overlayColor!.resolve({WidgetState.pressed}),
        Colors.transparent,
      );
      expect(
        button.style!.mouseCursor!.resolve({WidgetState.hovered}),
        SystemMouseCursors.click,
      );
      await mouse.removePointer();
    },
  );

  testWidgets(
    'places complete identifiers in a trailing wrap on narrow windows',
    (tester) async {
      await tester.pumpWidget(_app(width: 280, scale: 1.7));
      await tester.pumpAndSettle();
      final bv = find.text(_firstBvid);
      final av = find.text('av$_firstAid');
      final statsRect = tester.getRect(find.text(_statsLabel));
      final metadata = tester.getRect(find.byKey(_metadataKey));
      expect(tester.getTopLeft(bv).dy, greaterThan(statsRect.bottom));
      expect(tester.getTopLeft(av).dy, greaterThan(tester.getTopLeft(bv).dy));
      expect(tester.getTopRight(bv).dx, closeTo(metadata.right - 4, 1));
      expect(tester.getTopRight(av).dx, closeTo(metadata.right - 4, 1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'copies each complete identifier and follows the selected episode',
    (tester) async {
      final copied = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                copied.add((call.arguments as Map)['text'] as String);
              }
              return null;
            });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.pumpWidget(_app(bvid: 'bv${_firstBvid.substring(2)}'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_firstBvid));
      await tester.tap(find.text('av$_firstAid'));
      expect(copied, [_firstBvid, 'av$_firstAid']);

      await tester.pumpWidget(_app(bvid: _secondBvid, aid: _secondAid));
      await tester.pumpAndSettle();
      expect(find.text(_firstBvid), findsNothing);
      expect(find.text('av$_firstAid'), findsNothing);
      await tester.tap(find.text(_secondBvid));
      await tester.tap(find.text('av$_secondAid'));
      expect(copied, [
        _firstBvid,
        'av$_firstAid',
        _secondBvid,
        'av$_secondAid',
      ]);
    },
  );
}
