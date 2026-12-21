import 'package:ex_piliplus/models/common/enum_with_label.dart';

enum LivePreviewMode with EnumWithLabel {
  off('关闭'),
  hover('悬停预览'),
  automatic('自动预览');

  const LivePreviewMode(this.label);

  @override
  final String label;

  static LivePreviewMode fromStorage(Object? raw) =>
      raw is int && raw >= 0 && raw < values.length ? values[raw] : hover;
}
