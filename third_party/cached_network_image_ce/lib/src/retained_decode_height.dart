/// Preserve the current decode, never an intermediate resize request.
/// Do not retain an image more than 10% taller than its new target.
int? retainedDecodeHeight(int? current, int? target, int tolerance) {
  if (tolerance <= 0 || current == null || target == null || target <= 0) {
    return target;
  }
  final difference = current - target;
  if (difference < 0 || difference > tolerance || difference > target ~/ 10) {
    return target;
  }
  return current;
}
