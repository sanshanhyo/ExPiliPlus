import 'package:ex_piliplus/pages/rcmd/widgets/desktop_feed_layout.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:material_ui/material_ui.dart';

typedef DesktopSearchLayout = ({bool list, DesktopFeedDensity density});

class DesktopSearchPreferences extends ValueNotifier<DesktopSearchLayout> {
  DesktopSearchPreferences._()
    : super((
        list: GStorage.setting.get(layoutKey) == true,
        density: DesktopFeedDensity.values.firstWhere(
          (density) => density.name == GStorage.setting.get(densityKey),
          orElse: () => .standard,
        ),
      ));

  static final instance = DesktopSearchPreferences._();
  static const layoutKey = 'desktopSearchListLayout';
  static const densityKey = 'desktopSearchCardDensity';

  void selectLayout(bool list) {
    if (list == value.list) return;
    value = (list: list, density: value.density);
    GStorage.setting.put(layoutKey, list);
  }

  void selectDensity(DesktopFeedDensity density) {
    if (density == value.density) return;
    value = (list: value.list, density: density);
    GStorage.setting.put(densityKey, density.name);
  }

  Future<void> restoreDefault() async {
    await GStorage.setting.deleteAll([layoutKey, densityKey]);
    value = (list: false, density: .standard);
  }
}
