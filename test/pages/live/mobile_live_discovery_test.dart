import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/live/widgets/mobile_live_discovery.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: MediaQuery(
      data: const MediaQueryData(
        disableAnimations: true,
        textScaler: TextScaler.linear(1.8),
      ),
      child: Center(child: child),
    ),
  ),
);

void main() {
  testWidgets('narrow live tile keeps title and separate room actions', (
    tester,
  ) async {
    var taps = 0;
    var holds = 0;
    var more = 0;
    const title = '这是一个很长的直播间标题';
    const width = 139.0;
    await tester.pumpWidget(
      _host(
        SizedBox(
          width: width,
          height:
              width / Style.aspectRatio +
              mobileLiveCaptionHeight(const TextScaler.linear(1.8)),
          child: MobileLiveTile(
            cover: null,
            name: '特别长的直播用户名',
            title: title,
            area: '热门竞技游戏分区',
            watchers: '12.3万人正在看',
            onTap: () => taps++,
            onLongPress: () => holds++,
            feedback: IconButton(
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.more_vert),
              onPressed: () => more++,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('LIVE'), findsOneWidget);
    await tester.tap(find.text(title));
    await tester.longPress(find.text(title));
    await tester.tap(find.byIcon(Icons.more_vert));
    expect([taps, holds, more], [1, 1, 1]);
  });
  testWidgets(
    'compact and expanded live avatars honor large text and reduced motion',
    (tester) async {
      for (final large in [false, true]) {
        await tester.pumpWidget(
          _host(
            SizedBox(
              width: large ? 70 : 49,
              height: large ? 62 + 14 * 1.8 : 56,
              child: Center(
                child: LiveAvatar(src: null, large: large, name: '直播中的关注用户'),
              ),
            ),
          ),
        );
        expect(find.text('直播中的关注用户'), large ? findsOneWidget : findsNothing);
        expect(find.byIcon(Icons.graphic_eq_rounded), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
