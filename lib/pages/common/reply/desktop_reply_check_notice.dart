import 'dart:async';

import 'package:ex_piliplus/common/widgets/floating_notice.dart';
import 'package:ex_piliplus/common/widgets/selection_text.dart';
import 'package:material_ui/material_ui.dart';

/// Presents desktop comment checks without interrupting playback or typing.
class DesktopReplyCheckNotice {
  static const _resultDuration = Duration(seconds: 8);

  OverlayEntry? _entry;
  Timer? _timer;

  void show(
    OverlayState overlay, {
    required String title,
    required String message,
    required String closeLabel,
    ({String label, VoidCallback open})? appeal,
  }) {
    _dismiss();
    if (!overlay.mounted) return;

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) {
        final top = MediaQuery.paddingOf(context).top + kToolbarHeight + 12;
        return Positioned(
          top: top,
          left: 16,
          right: 16,
          bottom: 16,
          child: Align(
            alignment: Alignment.topRight,
            child: LayoutBuilder(
              builder: (context, limits) => SizedBox(
                width: 380,
                child: FloatingNotice(
                  icon: appeal == null
                      ? Icons.info_outline
                      : Icons.warning_amber,
                  title: title,
                  message: message,
                  messageBuilder: (context, text, style) => ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: (limits.maxHeight / 3).clamp(0.0, 220.0),
                    ),
                    child: SingleChildScrollView(
                      child: SelectionText(text, style: style),
                    ),
                  ),
                  actions: [
                    if (appeal != null)
                      TextButton(
                        onPressed: () {
                          if (_entry != entry) return;
                          _dismiss();
                          appeal.open();
                        },
                        child: Text(appeal.label),
                      ),
                    TextButton(
                      onPressed: () {
                        if (_entry == entry) _dismiss();
                      },
                      child: Text(closeLabel),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    _entry = entry;
    overlay.insert(entry);
    if (appeal == null) {
      _timer = Timer(_resultDuration, _dismiss);
    }
  }

  void _dismiss() {
    _timer?.cancel();
    _timer = null;
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
  }
}
