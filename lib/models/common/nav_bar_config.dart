import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/enum_with_label.dart';
import 'package:ex_piliplus/pages/dynamics/view.dart';
import 'package:ex_piliplus/pages/home/view.dart';
import 'package:ex_piliplus/pages/mine/view.dart';
import 'package:material_ui/material_ui.dart';

enum NavigationBarType implements EnumWithLabel {
  home(
    '首页',
    Icon(Icons.home_outlined),
    Icon(Icons.home),
    HomePage(),
  ),
  dynamics(
    '动态',
    Icon(CustomIcons.motion_photos_on_outlined),
    Icon(CustomIcons.motion_photos_on),
    DynamicsPage(),
  ),
  mine(
    '我的',
    Icon(Icons.person_outline),
    Icon(Icons.person),
    MinePage(),
  ),
  ;

  @override
  final String label;
  final Icon icon;
  final Icon selectIcon;
  final Widget page;

  const NavigationBarType(this.label, this.icon, this.selectIcon, this.page);

  static final List<NavigationBarType> desktopValues = List.unmodifiable(
    values.where((type) => type != mine),
  );

  static List<NavigationBarType> resolveOrder(
    Iterable<Object?>? savedOrder, {
    required bool desktop,
  }) {
    final available = desktop ? desktopValues : values;
    if (savedOrder == null || savedOrder.isEmpty) return available;

    final enabled = <NavigationBarType>{};
    for (final index in savedOrder.whereType<int>()) {
      if (index < 0 || index >= values.length) continue;
      final type = values[index];
      if (available.contains(type)) enabled.add(type);
    }
    if (enabled.isEmpty) return desktop ? const [home] : available;
    return enabled.toList(growable: false);
  }

  static int resolveStartIndex(
    List<NavigationBarType> enabled,
    int savedStartPage,
  ) {
    final index = enabled.indexWhere((type) => type.index == savedStartPage);
    return index < 0 ? 0 : index;
  }

  String localizedLabel(AppLocalizations l10n) => switch (this) {
    .home => l10n.navigationHome,
    .dynamics => l10n.navigationFeed,
    .mine => l10n.navigationMe,
  };
}
