import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/services/ojinjinnet_nano.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

class OjinjinScoreDialog extends StatefulWidget {
  const OjinjinScoreDialog({super.key, required this.text});

  final String text;

  @override
  State<OjinjinScoreDialog> createState() => _OjinjinScoreDialogState();
}

class _OjinjinScoreDialogState extends State<OjinjinScoreDialog> {
  late final Future<double> _score = OjinjinNano.score(widget.text);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.replyNanoScoreTitle),
      content: FutureBuilder<double>(
        future: _score,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text(l10n.replyNanoScoreFailed);
          }
          if (!snapshot.hasData) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox.square(
                  dimension: 20,
                  child: GlassMotion.ring(),
                ),
                const SizedBox(width: 16),
                Text(l10n.commonLoading),
              ],
            );
          }
          return Text(
            snapshot.requireData.toStringAsFixed(4),
            style: Theme.of(context).textTheme.headlineMedium,
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonConfirm),
        ),
      ],
    );
  }
}
