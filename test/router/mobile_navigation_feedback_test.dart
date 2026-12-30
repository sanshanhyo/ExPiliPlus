import 'dart:async';

import 'package:yuri/common/widgets/visual_effects.dart';
import 'package:yuri/pages/dynamics/widgets/author_wheel_motion.dart';
import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/utils/feed_back.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Settings extends Fake implements Box<dynamic> {
  final backing = <String, dynamic>{};
  final events = StreamController<BoxEvent>.broadcast(sync: true);

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      backing[key] ?? defaultValue;

  @override
  Stream<BoxEvent> watch({dynamic key}) => events.stream;
}

void main() {
  final settings = _Settings();
  setUpAll(() => GStorage.setting = settings);
  tearDownAll(settings.events.close);
  tearDown(() {
    settings.backing.clear();
    Get.reset();
  });

  testWidgets(
    'explicit haptics respect live changes and independent wheel preference',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      final context = tester.element(find.byType(Navigator));
      final pulses = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            pulses.add(call.arguments);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      void sendAll() {
        feedBack();
        feedBack(HapticFeedback.mediumImpact);
        feedBack(HapticFeedback.heavyImpact);
        feedBack(HapticFeedback.vibrate);
        feedBack(HapticFeedback.selectionClick);
        longPressFeedback(context);
      }

      settings.backing[SettingBoxKey.feedBackEnable] = false;
      settings.backing[SettingBoxKey.authorWheelHaptics] = true;
      sendAll();
      await tester.pump();
      expect(pulses, isEmpty);
      defaultWheelPulse(WheelPulse.tick);
      await tester.pump();
      expect(pulses, ['HapticFeedbackType.selectionClick']);
      pulses.clear();
      settings.backing[SettingBoxKey.feedBackEnable] = true;
      settings.backing[SettingBoxKey.authorWheelHaptics] = false;
      defaultWheelPulse(WheelPulse.tick);
      sendAll();
      await tester.pump();
      expect(pulses, [
        'HapticFeedbackType.lightImpact',
        'HapticFeedbackType.mediumImpact',
        'HapticFeedbackType.heavyImpact',
        null,
        'HapticFeedbackType.selectionClick',
        null,
      ]);
      pulses.clear();
      settings.backing.clear();
      sendAll();
      await tester.pump();
      expect(pulses, isEmpty);
    },
  );

  testWidgets(
    'direct page respects speed, typed return and reduced motion on pop',
    (tester) async {
      Get.rootController.defaultTransition = Transition.cupertino;
      settings.backing[SettingBoxKey.mobileMotionSpeed] =
          VisualSpeed.half.index;
      final key = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(420, 800)),
          child: VisualEffectsHost(
            child: MaterialApp(
              navigatorKey: key,
              home: const Text('source'),
            ),
          ),
        ),
      );
      final route = MobilePageRoute<int>(
        page: () => const Text('select'),
        settings: const RouteSettings(name: '/choose', arguments: 123),
      );
      final selected = key.currentState!.push<int>(route);
      await tester.pumpAndSettle();
      expect(route.settings.arguments, 123);
      expect(VisualEffects.read(key.currentContext).speed, VisualSpeed.half);
      expect(route.navigator, key.currentState);
      expect(route.transitionDuration, const Duration(milliseconds: 540));
      expect(
        route.reverseTransitionDuration,
        const Duration(milliseconds: 460),
      );
      settings.backing[SettingBoxKey.mobileReduceMotion] = true;
      settings.events.add(
        const BoxEvent(SettingBoxKey.mobileReduceMotion, true, false),
      );
      await tester.pump();
      expect(route.reverseTransitionDuration, Duration.zero);
      key.currentState!.pop(42);
      await tester.pumpAndSettle();
      expect(await selected, 42);
      expect(find.text('source'), findsOneWidget);
    },
  );

  testWidgets(
    'direct destinations preserve route name, arguments, duplicate policy and record result',
    (tester) async {
      await tester.pumpWidget(
        const GetMaterialApp(home: Text('root')),
      );
      await tester.pumpAndSettle();
      final result = MobilePageRoute.open<({int id, String title})>(
        const Text('pick'),
        routeName: 'replyPicker',
        arguments: 17,
      );
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/replyPicker');
      expect(Get.arguments, 17);
      expect(
        MobilePageRoute.open<void>(
          const Text('again'),
          routeName: 'replyPicker',
        ),
        isNull,
      );
      final another = MobilePageRoute.openBuilder<void>(
        () => const Text('nested'),
        routeName: 'replyPicker',
        preventDuplicates: false,
      );
      await tester.pumpAndSettle();
      expect(find.text('nested'), findsOneWidget);
      Get.back<void>();
      await tester.pumpAndSettle();
      await another;
      expect(find.text('pick'), findsOneWidget);
      Get.back(result: (id: 5, title: 'test'));
      await tester.pumpAndSettle();
      expect(await result, (id: 5, title: 'test'));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
