import 'package:ex_piliplus/common/widgets/macos_accessibility_messenger.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final delegate = binding.defaultBinaryMessenger;
  const channel = SystemChannels.accessibility;

  test(
    'macOS delivers semantics events unchanged without retaining replies',
    () async {
      final sent = <ByteData?>[];
      final messenger = MacOSAccessibilityMessenger(delegate, (
        name,
        payload,
        reply,
      ) {
        expect(name, channel.name);
        expect(reply, isNull);
        sent.add(payload);
      });
      for (final type in ['tap', 'longPress', 'focus', 'tooltip', 'announce']) {
        final bytes = channel.codec.encodeMessage({
          'type': type,
          'data': {'message': 'hello'},
          'nodeId': 1,
        });
        expect(await messenger.send(channel.name, bytes), isNull);
        expect(sent.last, same(bytes));
      }
      expect(sent, hasLength(5));
    },
  );

  test(
    'queries, unfamiliar payloads and other channels retain replies',
    () async {
      final messenger = MacOSAccessibilityMessenger(
        delegate,
        (_, _, _) => fail('unexpected notification'),
      );
      final answer = ByteData(2);
      for (final name in [channel.name, 'application/example']) {
        delegate.setMockMessageHandler(name, (_) async => answer);
        addTearDown(() => delegate.setMockMessageHandler(name, null));
        for (final message in [
          channel.codec.encodeMessage({'type': 'query', 'data': {}}),
          if (name != channel.name)
            channel.codec.encodeMessage({'type': 'tap', 'data': {}}),
          ByteData(0),
          null,
        ]) {
          expect(await messenger.send(name, message), same(answer));
        }
      }
    },
  );
}
