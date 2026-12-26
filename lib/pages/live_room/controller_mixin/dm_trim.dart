part of 'package:ex_piliplus/pages/live_room/controller.dart';

mixin _LiveDMTrimMixin on _LiveDataMixin, _LiveDMMixin {
  int chatSimpleIndex = 0;
  int _trimDmIndex = 0;
  int get trimDmIndex => _trimDmIndex;

  void _trimDm() {
    final trimCount = messages.length - _trimDmIndex;
    if (trimCount > _kTrimCount) {
      final endIndex = messages.length - _kMaxChatCount;
      final canTrim = (chatSimpleIndex - endIndex) > _kSafeTrimIndex;
      if (canTrim) {
        if (PlatformUtils.isMobile) {
          // Keep the visible indices stable; only the batch should notify.
          messages.rawValue.fillRange(_trimDmIndex, endIndex);
        } else {
          messages.fillRangeOnly(_trimDmIndex, endIndex);
        }
        _trimDmIndex = endIndex;
      }
    }
  }
}
