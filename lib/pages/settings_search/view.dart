import 'package:ex_piliplus/pages/setting/mobile_settings_panel.dart';
import 'package:material_ui/material_ui.dart';

class SettingsSearchPage extends StatelessWidget {
  const SettingsSearchPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const MobileSettingsPanel(autofocusSearch: true);
}
