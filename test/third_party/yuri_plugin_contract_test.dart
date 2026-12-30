import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:gt3_flutter_plugin/gt3_flutter_plugin.dart';

void main() {
  testWidgets('rawValue reads do not subscribe a player widget', (
    tester,
  ) async {
    final tracked = 0.obs;
    final untracked = 1.obs;
    var builds = 0;
    await tester.pumpWidget(
      Obx(() {
        builds++;
        return Text(
          '${tracked.value}:${untracked.rawValue}',
          textDirection: TextDirection.ltr,
        );
      }),
    );
    expect(find.text('0:1'), findsOneWidget);
    untracked.value = 2;
    await tester.pump();
    expect(builds, 1);
    tracked.value = 3;
    await tester.pump();
    expect(find.text('3:2'), findsOneWidget);
    expect(builds, 2);
  });

  group('iOS verification bridge', () {
    const channel = MethodChannel('gt3_flutter_plugin');
    const codec = StandardMethodCodec();
    final messenger =
        TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    final calls = <MethodCall>[];

    setUp(() {
      calls.clear();
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
    });
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    Future<void> emit(String event, [Map<String, Object>? arguments]) async {
      await messenger.handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(MethodCall(event, arguments)),
        null,
      );
    }

    testWidgets('registers before start and accepts only one session', (
      tester,
    ) async {
      final pending = Gt3FlutterPlugin.verify('gt', 'challenge');
      await tester.pump();
      expect(calls.map((call) => call.method), [
        'initWithConfig',
        'startCaptcha',
      ]);
      expect(calls.last.arguments['challenge'], 'challenge');
      expect(await Gt3FlutterPlugin.verify('other', 'second'), isNull);
      await emit('onShow');
      await emit('onResult', {
        'code': '1',
        'result': {'geetest_validate': 'accepted'},
      });
      expect(await pending, {'geetest_validate': 'accepted'});
    });

    testWidgets('cancellation and errors release the next session', (
      tester,
    ) async {
      for (final event in ['onClose', 'onError', 'onResult']) {
        final pending = Gt3FlutterPlugin.verify('gt', 'challenge');
        await tester.pump();
        await emit(event, {'code': '0'});
        expect(await pending, isNull);
      }
      expect(calls, hasLength(6));
    });
  });
}
