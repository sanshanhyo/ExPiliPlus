import 'dart:async' show unawaited;

import 'package:yuri/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart' show BuildContext, Feedback;

// Read Hive's in-memory preference at the point of use. Imports and resets
// can change it without calling the switch's onChanged callback.
bool? _feedbackOverride;
bool get enableFeedback => _feedbackOverride ?? Pref.feedBackEnable;

@visibleForTesting
set enableFeedback(bool? enabled) => _feedbackOverride = enabled;

/// Wheel detents have their own user preference; they never pass through here.
void feedBack([Future<void> Function() pulse = HapticFeedback.lightImpact]) {
  if (enableFeedback) unawaited(pulse());
}

void longPressFeedback(BuildContext context) {
  if (enableFeedback) unawaited(Feedback.forLongPress(context));
}
