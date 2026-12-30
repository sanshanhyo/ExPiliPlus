import 'package:yuri/common/widgets/button/desktop_back_button.dart';
import 'package:yuri/pages/setting/pages/mobile_tools.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/extension/num_ext.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class FontSizeSelectPage extends StatefulWidget {
  const FontSizeSelectPage({super.key});

  @override
  State<FontSizeSelectPage> createState() => _FontSizeSelectPageState();
}

class _FontSizeSelectPageState extends State<FontSizeSelectPage> {
  List<double> list = List.generate(16, (index) => 0.85 + index * 0.05);
  late double minSize = list.first;
  late double maxSize = list.last;
  double currentSize = Pref.defaultTextScale;

  void setFontSize() {
    GStorage.setting.put(SettingBoxKey.defaultTextScale, currentSize);
    Get
      ..back(result: currentSize)
      ..appUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (PlatformUtils.isMobile) {
      final l = context.l10n;
      return Scaffold(
        appBar: toolAppBar(
          title: Text(l.settingsFontSize),
          actions: [
            IconButton(
              tooltip: l.settingsReset,
              onPressed: () => setState(() => currentSize = 1.0),
              icon: const Icon(Icons.restart_alt_rounded),
            ),
            IconButton.filledTonal(
              tooltip: l.commonConfirm,
              onPressed: setFontSize,
              icon: const Icon(Icons.check_rounded),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              TypeScalePreview(scale: currentSize),
              const SizedBox(height: 18),
              ToolGroup(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                children: [
                  Column(
                    children: [
                      Text(
                        '${(currentSize * 100).round()}%',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      Row(
                        children: [
                          const Text('A', style: TextStyle(fontSize: 13)),
                          Expanded(
                            child: Slider(
                              min: minSize,
                              max: maxSize,
                              divisions: list.length - 1,
                              value: currentSize.clamp(minSize, maxSize),
                              semanticFormatterCallback: (v) =>
                                  '${(v * 100).round()}%',
                              onChanged: (value) => setState(
                                () => currentSize = value.toPrecision(2),
                              ),
                            ),
                          ),
                          const Text('A', style: TextStyle(fontSize: 22)),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        leading: DesktopBackButton.leading(context),
        actions: [
          TextButton(
            onPressed: () {
              currentSize = 1.0;
              setFontSize();
            },
            child: Text(context.l10n.settingsReset),
          ),
          TextButton(
            onPressed: setFontSize,
            child: Text(context.l10n.commonConfirm),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: Text(
                  context.l10n.settingsCurrentFontSize(
                    currentSize == 1.0
                        ? context.l10n.commonDefault
                        : currentSize.toString(),
                  ),
                  style: TextStyle(fontSize: 14 * currentSize),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: theme.colorScheme.primary.withValues(alpha: 0.3),
                  ),
                ),
                color: theme.colorScheme.surface,
              ),
              child: Row(
                children: [
                  Text(context.l10n.settingsSmall),
                  Expanded(
                    child: Slider(
                      min: minSize,
                      value: currentSize,
                      max: maxSize,
                      divisions: list.length - 1,
                      secondaryTrackValue: 1,
                      onChanged: (double val) {
                        currentSize = val.toPrecision(2);
                        setState(() {});
                      },
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    context.l10n.settingsLarge,
                    style: const TextStyle(fontSize: 20),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
