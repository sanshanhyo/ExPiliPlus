import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/space/space/data.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/desktop_author_hover_card.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(
  WidgetTester tester, {
  required int mid,
  required Future<LoadingState<SpaceData>> Function(int, CancelToken) load,
}) => tester.pumpWidget(
  MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Center(
        child: DesktopAuthorHoverCard(
          mid: mid,
          name: '作者名片',
          face: null,
          loadSpace: load,
          child: const SizedBox.square(
            key: Key('avatar'),
            dimension: 36,
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('hover delays the request and caches the space preview', (
    tester,
  ) async {
    var requests = 0;
    await _pump(
      tester,
      mid: 101,
      load: (mid, token) async {
        expect(mid, 101);
        requests++;
        return Success(
          SpaceData.fromJson({
            'card': {'fans': 123, 'sign': '作者简介'},
            'archive': {
              'item': [
                {'title': '最新投稿'},
                {'title': '第二条投稿'},
                {'title': '更早投稿'},
              ],
            },
          }),
        );
      },
    );
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer();
    addTearDown(gesture.removePointer);
    final avatar = tester.getCenter(find.byKey(const Key('avatar')));
    await gesture.moveTo(avatar);
    await tester.pump(const Duration(milliseconds: 400));
    expect(requests, 0);
    expect(find.text('作者名片'), findsNothing);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(requests, 1);
    expect(find.text('作者名片'), findsOneWidget);
    expect(find.text('123 粉丝'), findsOneWidget);
    expect(find.text('作者简介'), findsOneWidget);
    expect(find.text('最新投稿'), findsOneWidget);
    expect(find.text('第二条投稿'), findsOneWidget);
    expect(find.text('更早投稿'), findsNothing);

    await gesture.moveTo(const Offset(10, 10));
    await tester.pump();
    expect(find.text('作者名片'), findsNothing);
    await gesture.moveTo(avatar);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('作者名片'), findsOneWidget);
    expect(requests, 1);
  });

  testWidgets('leaving an avatar cancels the pending preview request', (
    tester,
  ) async {
    final response = Completer<LoadingState<SpaceData>>();
    CancelToken? active;
    await _pump(
      tester,
      mid: 102,
      load: (_, token) {
        active = token;
        return response.future;
      },
    );
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer();
    addTearDown(gesture.removePointer);
    await gesture.moveTo(tester.getCenter(find.byKey(const Key('avatar'))));
    await tester.pump(const Duration(milliseconds: 600));
    expect(active?.isCancelled, isFalse);

    await gesture.moveTo(const Offset(10, 10));
    await tester.pump();
    expect(active?.isCancelled, isTrue);
    response.complete(const Error('cancelled'));
    await tester.pumpAndSettle();
    expect(find.text('作者名片'), findsNothing);
  });
}
