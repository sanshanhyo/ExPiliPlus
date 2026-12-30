import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/models_new/live/live_follow/data.dart';
import 'package:yuri/pages/dynamics/widgets/author_wheel.dart';
import 'package:yuri/pages/dynamics/widgets/author_wheel_motion.dart';
import 'package:yuri/pages/live_room/widgets/live_room_wheel.dart';
import 'package:yuri/utils/settings_import_schema.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('live room wheel switch only accepts booleans', () {
    SettingsImportSchema.validateSettings({SettingBoxKey.liveRoomWheel: false});
    expect(
      () => SettingsImportSchema.validateSettings({
        SettingBoxKey.liveRoomWheel: 1,
      }),
      throwsFormatException,
    );
  });

  for (final left in [true, false]) {
    testWidgets(
      'live wheel: ${left ? 'left' : 'right'} inside chat only switches on release',
      (tester) async {
        tester.view
          ..physicalSize = const Size(390, 844)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final rooms = <int>[];
        final pulses = <WheelPulse>[];
        final page = LiveFollowData.fromJson({
          'totalPage': 1,
          'list': [
            {'roomid': 1, 'live_status': 1, 'uname': 'First'},
            {'roomid': 2, 'live_status': 0, 'uname': 'Offline'},
            {'roomid': 1, 'live_status': 1, 'uname': 'Duplicate'},
            {
              'roomid': '3',
              'live_status': 1,
              'uname': 'Next',
              'title': 'Next live title',
            },
          ],
        });
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: appLocalizationsDelegates,
            locale: const Locale('en'),
            home: Scaffold(
              body: LiveRoomWheelGesture(
                roomId: 1,
                allowStart: (point) => point.dy >= 460,
                request: (_) async => page,
                onRoom: rooms.add,
                pulse: pulses.add,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final x = left ? 8.0 : 382.0;
        final delta = left ? 48.0 : -48.0;
        await tester.dragFrom(Offset(x, 350), Offset(delta, 0));
        await tester.pumpAndSettle();
        expect(pulses, isEmpty);
        final cancel = await tester.startGesture(Offset(x, 580));
        await cancel.moveBy(Offset(delta, 0));
        await tester.pump();
        expect(find.text('First'), findsOneWidget);
        await cancel.moveBy(Offset(delta * 4, 0));
        await tester.pump();
        await cancel.up();
        await tester.pumpAndSettle();
        expect(rooms, isEmpty);
        expect(pulses, contains(WheelPulse.cancel));
        final drag = await tester.startGesture(Offset(x, 580));
        await drag.moveBy(Offset(delta, 0));
        await drag.moveBy(const Offset(0, -48));
        await tester.pump();
        expect(find.text('Next'), findsOneWidget);
        expect(find.text('Next live title'), findsOneWidget);
        expect(rooms, isEmpty);
        await drag.up();
        await tester.pumpAndSettle();
        expect(rooms, [3]);
        expect(pulses.last, WheelPulse.confirm);
      },
    );
  }

  testWidgets('no alternative live room leaves edges free', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        locale: const Locale('en'),
        home: Scaffold(
          body: LiveRoomWheelGesture(
            roomId: 1,
            request: (_) async => LiveFollowData.fromJson({
              'list': [
                {'roomid': 1, 'live_status': 1},
              ],
            }),
            allowStart: (_) => true,
            onRoom: (_) => fail('Cannot switch to current room'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AuthorWheel), findsNothing);
  });
}
