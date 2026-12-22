import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/services/qr_image_recognizer.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

class QrRecognitionPage extends StatefulWidget {
  const QrRecognitionPage({super.key});

  @override
  State<QrRecognitionPage> createState() => _QrRecognitionPageState();
}

class _QrRecognitionPageState extends State<QrRecognitionPage> {
  bool _busy = false;
  QrImageSummary? _summary;
  QrImageFailure? _failure;
  bool _pickerFailed = false;

  Future<void> _pickImage(ImageSource source) async {
    setState(() {
      _busy = true;
      _summary = null;
      _failure = null;
      _pickerFailed = false;
    });
    try {
      final file = await ImagePicker().pickImage(source: source);
      if (file == null || !mounted) return;
      if (await file.length() > maxQrImageBytes) {
        throw const QrImageException(QrImageFailure.imageTooLarge);
      }
      final bytes = await file.readAsBytes();
      final summary = await compute(recognizeQrImage, bytes);
      if (mounted) setState(() => _summary = summary);
    } on QrImageException catch (error) {
      if (mounted) setState(() => _failure = error.failure);
    } catch (_) {
      if (mounted) setState(() => _pickerFailed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final summary = _summary;
    final message = _pickerFailed
        ? l10n.qrRecognitionPickerFailed
        : switch (_failure) {
            QrImageFailure.unsupportedImage => l10n.qrRecognitionInvalidImage,
            QrImageFailure.imageTooLarge => l10n.qrRecognitionImageTooLarge,
            QrImageFailure.noQrCode => l10n.qrRecognitionNotFound,
            null => null,
          };
    return Scaffold(
      appBar: AppBar(title: Text(l10n.qrRecognitionTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(24),
            shrinkWrap: true,
            children: [
              const Icon(Icons.qr_code_scanner, size: 72),
              const SizedBox(height: 24),
              Text(l10n.qrRecognitionDescription, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              if (PlatformUtils.isMobile) ...[
                FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _pickImage(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: Text(l10n.qrRecognitionTakePhoto),
                ),
                const SizedBox(height: 12),
              ],
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _pickImage(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(l10n.qrRecognitionChooseImage),
              ),
              if (_busy) ...[
                const SizedBox(height: 24),
                const Center(child: GlassMotion.dots()),
              ],
              if (message != null) ...[
                const SizedBox(height: 24),
                Text(message, textAlign: TextAlign.center),
              ],
              if (summary != null) ...[
                const SizedBox(height: 24),
                Text(
                  switch (summary.kind) {
                    QrContentKind.bilibiliLogin => l10n.qrRecognitionBiliLogin,
                    QrContentKind.website => l10n.qrRecognitionWebsite(
                      summary.host!,
                    ),
                    QrContentKind.other => l10n.qrRecognitionOther,
                  },
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
