import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/widgets/custom_icon.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';

/// Community submission is independent of local detection and existing markers.
class SponsorSegmentButton extends StatelessWidget {
  const SponsorSegmentButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: GStorage.setting.watch(key: SettingBoxKey.enableSponsorBlock),
    builder: (context, _) => Pref.enableSponsorBlock
        ? SizedBox(
            width: 40,
            height: 34,
            child: IconButton(
              tooltip: context.l10n.playerSubmitSegment,
              style: const ButtonStyle(padding: WidgetStatePropertyAll(.zero)),
              onPressed: onPressed,
              icon: const Icon(
                CustomIcons.shield_play_arrow,
                size: 20,
                color: Colors.white,
              ),
            ),
          )
        : const SizedBox.shrink(),
  );
}
