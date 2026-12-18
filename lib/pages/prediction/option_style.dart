import 'package:material_ui/material_ui.dart';

Color predictionOptionColor(
  double percent,
  double highest,
  Brightness brightness,
) {
  final nearHighest = highest - percent <= 10.000000001;
  return brightness == Brightness.dark
      ? (nearHighest ? Colors.blue.shade300 : Colors.green.shade300)
      : (nearHighest ? Colors.blue.shade700 : Colors.green.shade700);
}

String formatPredictionPercent(double percent) =>
    '${percent.toStringAsFixed(percent % 1 == 0 ? 0 : 1)}%';
