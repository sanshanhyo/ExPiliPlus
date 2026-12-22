import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'dart:async';

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/ojinjinnet_score_dialog.dart';
import 'package:ex_piliplus/services/ojinjinnet_nano.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  const iosVariant = TargetPlatformVariant({TargetPlatform.iOS});

  tearDown(() {
    messenger.setMockMethodCallHandler(OjinjinNano.channel, null);
  });

  Future<void> showScore(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const OjinjinScoreDialog(text: '合成测试评论'),
              ),
              child: const Text('Open score'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open score'));
    await tester.pump();
  }

  testWidgets('shows a numeric score and runs only once', (tester) async {
    final result = Completer<double>();
    var calls = 0;
    messenger.setMockMethodCallHandler(OjinjinNano.channel, (_) {
      calls++;
      return result.future;
    });
    await showScore(tester);
    expect(find.byType(GlassMotion), findsOneWidget);
    expect(calls, 1);
    result.complete(0.123456);
    await tester.pumpAndSettle();
    expect(find.text('0.1235'), findsOneWidget);
    expect(find.text('合成测试评论'), findsNothing);
    expect(calls, 1);
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(find.byType(OjinjinScoreDialog), findsNothing);
  }, variant: iosVariant);

  testWidgets('native failure shows a generic error without payload', (
    tester,
  ) async {
    messenger.setMockMethodCallHandler(OjinjinNano.channel, (_) {
      throw PlatformException(code: 'model_error', message: 'private payload');
    });
    await showScore(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('Couldn’t calculate'), findsOneWidget);
    expect(find.textContaining('private payload'), findsNothing);
  }, variant: iosVariant);

  testWidgets('dismissing pending inference safely ignores its result', (
    tester,
  ) async {
    final result = Completer<double>();
    messenger.setMockMethodCallHandler(
      OjinjinNano.channel,
      (_) => result.future,
    );
    await showScore(tester);
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    result.complete(0.9);
    await tester.pump();
    expect(find.byType(OjinjinScoreDialog), findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: iosVariant);
}
