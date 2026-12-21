import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_player_quick_actions.dart';
import 'package:ex_piliplus/pages/video/widgets/player_quick_actions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _gear({
  required List<String> ids,
  required ValueChanged<String> onSelected,
  bool local = false,
  double scale = 1,
}) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: Scaffold(
        body: Center(
          child: PopupMenuButton<VoidCallback>(
            key: const ValueKey('gear'),
            constraints: const BoxConstraints(minWidth: 220, maxWidth: 290),
            itemBuilder: (context) => [
              DesktopPlayerQuickActions(
                actions: [
                  for (final id in ids.where(
                    PlayerQuickActionConfig.isDesktopShortcut,
                  ))
                    (
                      id: id,
                      icon: Icons.cloud_outlined,
                      title: id,
                      active: id == PlayerQuickActionId.audioOnly,
                      run: () => onSelected(id),
                    ),
                ],
                onEdit: () => onSelected('edit'),
              ),
              if (!local)
                PopupMenuItem(
                  value: () => onSelected(PlayerQuickActionId.cdnSettings),
                  child: const Text('CDN settings'),
                ),
              PopupMenuItem(
                value: () => onSelected('more'),
                child: const Text('More'),
              ),
            ],
            onSelected: (callback) => callback(),
          ),
        ),
      ),
    ),
  ),
);

Finder _button(String id) => find.byKey(ValueKey('desktop-quick-$id'));
const _edit = ValueKey('desktop-edit-player-actions');
Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('gear')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('CDN is available by default and closes only the gear menu', (
    tester,
  ) async {
    final selected = <String>[];
    await tester.pumpWidget(
      _gear(
        ids: PlayerQuickActionConfig.normalize(null),
        onSelected: selected.add,
      ),
    );
    await _open(tester);
    expect(find.text('CDN settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(_button(PlayerQuickActionId.cdnSettings), findsNothing);
    expect(_button(PlayerQuickActionId.sleepTimer), findsNothing);
    await tester.tap(find.text('CDN settings'));
    await tester.pumpAndSettle();
    expect(selected, [PlayerQuickActionId.cdnSettings]);
    expect(find.byType(DesktopPlayerQuickActions), findsNothing);
    await _open(tester);
    await tester.tap(find.byKey(_edit));
    await tester.pumpAndSettle();
    expect(selected, [PlayerQuickActionId.cdnSettings, 'edit']);
  });

  testWidgets('a custom order wraps at narrow widths and keeps all buttons', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(280, 420);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ids = PlayerQuickActionConfig.all.take(7).toList().reversed.toList();
    final selected = <String>[];
    await tester.pumpWidget(
      _gear(ids: ids, onSelected: selected.add, scale: 1.5),
    );
    await _open(tester);
    expect(tester.takeException(), isNull);
    expect(_button(PlayerQuickActionId.cdnSettings), findsNothing);
    expect(
      tester.getTopLeft(_button(ids.first)).dy,
      lessThan(tester.getTopLeft(_button(ids.last)).dy),
    );
    expect(
      tester.getCenter(_button(ids.first)).dx,
      lessThan(tester.getCenter(_button(ids[1])).dx),
    );
    await tester.ensureVisible(_button(ids.last));
    await tester.pumpAndSettle();
    await tester.tap(_button(ids.last));
    await tester.pumpAndSettle();
    expect(selected, [ids.last]);
  });

  testWidgets('offline CDN is hidden; hiding all shortcuts keeps edit', (
    tester,
  ) async {
    final selected = <String>[];
    await tester.pumpWidget(
      _gear(
        ids: const [PlayerQuickActionId.cdnSettings],
        onSelected: selected.add,
        local: true,
      ),
    );
    await _open(tester);
    expect(find.text('CDN settings'), findsNothing);
    expect(_button(PlayerQuickActionId.cdnSettings), findsNothing);
    await tester.tap(find.byKey(_edit));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_gear(ids: const [], onSelected: selected.add));
    await _open(tester);
    expect(_button(PlayerQuickActionId.cdnSettings), findsNothing);
    expect(find.byKey(_edit), findsOneWidget);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(selected, ['edit', 'more']);
  });
}
