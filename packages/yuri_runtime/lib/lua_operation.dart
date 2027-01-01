/// Plain Dart descriptors shared by SDK tooling and the capability router.
class LuaOperation {
  const LuaOperation(
    this.label, {
    this.permissions = const [],
    this.args = const {},
    this.resultFields = const {},
    this.result = 'table',
    this.interactive = false,
  });
  final String label;
  final List<String> permissions;
  final Map<String, String> args, resultFields;
  final String result;
  final bool interactive;
  Map<String, Object?> toJson() => {
    'label': label,
    'permissions': permissions,
    'args': args,
    'result': result,
    'resultFields': resultFields,
    'interactive': interactive,
  };
}
