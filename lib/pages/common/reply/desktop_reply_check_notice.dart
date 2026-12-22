import 'package:ex_piliplus/common/widgets/floating_notice.dart';
import 'package:ex_piliplus/common/widgets/selection_text.dart';
import 'package:material_ui/material_ui.dart';

/// Presents desktop comment checks without interrupting playback or typing.
class DesktopReplyCheckNotice {
  final _channel = NoticeChannel();

  void show(
    OverlayState overlay, {
    required String title,
    required String message,
    required String closeLabel,
    ({String label, VoidCallback open})? appeal,
  }) {
    _channel.show(
      overlay,
      closeLabel: closeLabel,
      duration: Duration(seconds: appeal == null ? 8 : 16),
      notice: FloatingNotice(
        icon: appeal == null ? Icons.info_outline : Icons.warning_amber,
        title: title,
        message: message,
        messageBuilder: (context, text, style) => ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: (MediaQuery.sizeOf(context).height / 3).clamp(
              0.0,
              220.0,
            ),
          ),
          child: SingleChildScrollView(
            primary: false,
            child: SelectionText(text, style: style),
          ),
        ),
        actions: [
          if (appeal != null)
            TextButton(
              onPressed: () {
                _channel.hide();
                appeal.open();
              },
              child: Text(appeal.label),
            ),
        ],
      ),
    );
  }
}
