import 'package:ex_piliplus/services/ojinjinnet_nano.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(OjinjinNano.channel, null);
  });

  test(
    'passes the original comment only on request and accepts a score',
    () async {
      MethodCall? received;
      messenger.setMockMethodCallHandler(OjinjinNano.channel, (call) async {
        received = call;
        return 0.234567;
      });
      expect(received, isNull);
      expect(await OjinjinNano.score('  合成测试评论🙂  '), 0.234567);
      expect(received?.method, 'score');
      expect(received?.arguments, {'text': '  合成测试评论🙂  '});
    },
  );

  test('empty comments never invoke native inference', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(OjinjinNano.channel, (_) async {
      calls++;
      return 0.5;
    });
    await expectLater(OjinjinNano.score(' \n '), throwsArgumentError);
    expect(calls, 0);
  });

  for (final invalid in <Object?>[null, '0.5', -0.1, 1.1, double.nan]) {
    test('rejects invalid native score $invalid', () async {
      messenger.setMockMethodCallHandler(
        OjinjinNano.channel,
        (_) async => invalid,
      );
      await expectLater(OjinjinNano.score('合成测试'), throwsFormatException);
    });
  }

  test('preserves native failures for the UI to handle', () async {
    messenger.setMockMethodCallHandler(OjinjinNano.channel, (_) {
      throw PlatformException(code: 'unavailable');
    });
    await expectLater(
      OjinjinNano.score('合成测试'),
      throwsA(isA<PlatformException>()),
    );
  });
}
