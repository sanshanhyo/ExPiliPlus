import 'dart:async';
import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Updates the sample while dragging and commits the preference at release.
class DesktopSettingNumber extends StatefulWidget {
  const DesktopSettingNumber({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.suffix = '',
    this.factor = 1,
    this.digits = 0,
    this.divisions,
    this.preview,
    this.onPreview,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final double factor;
  final int digits;
  final int? divisions;
  final String suffix;
  final ValueChanged<double> onChanged;
  final Widget Function(BuildContext context, double value)? preview;
  final ValueChanged<double?>? onPreview;

  @override
  State<DesktopSettingNumber> createState() => _DesktopSettingNumberState();
}

class _DesktopSettingNumberState extends State<DesktopSettingNumber> {
  final _focus = FocusNode();
  late final _input = TextEditingController(text: _format(widget.value));
  late double _value = widget.value;
  late double _committed = widget.value;
  bool _dragging = false;
  Timer? _repeat;

  void _step(int direction) {
    final step = widget.divisions != null && widget.divisions! > 0
        ? (widget.max - widget.min) / widget.divisions!
        : 1 / (math.pow(10, widget.digits) * widget.factor);
    _commit((_value + direction * step).clamp(widget.min, widget.max));
  }

  Widget _stepper(int direction) => GestureDetector(
    onLongPressStart: (_) {
      _repeat?.cancel();
      _step(direction);
      _repeat = Timer.periodic(
        const Duration(milliseconds: 110),
        (_) => _step(direction),
      );
    },
    onLongPressEnd: (_) => _repeat?.cancel(),
    onLongPressCancel: () => _repeat?.cancel(),
    child: IconButton(
      constraints: const BoxConstraints.tightFor(width: 26, height: 32),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      iconSize: 16,
      tooltip: direction > 0 ? '+' : '−',
      icon: Icon(direction > 0 ? Icons.add : Icons.remove),
      onPressed: () => _step(direction),
    ),
  );

  String _format(double value) =>
      (value * widget.factor).toStringAsFixed(widget.digits);

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(DesktopSettingNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && !_focus.hasFocus && oldWidget.value != widget.value) {
      _committed = _value = widget.value;
      _input.text = _format(widget.value);
    }
  }

  void _commit(double value) {
    final rounded = double.parse(_format(value)) / widget.factor;
    setState(() {
      _value = rounded;
      _input.text = _format(rounded);
    });
    if (_committed != rounded) {
      _committed = rounded;
      widget.onChanged(rounded);
    }
    widget.onPreview?.call(null);
  }

  double? _parse(String input) {
    final value = double.tryParse(input.replaceAll(',', '.'));
    if (value == null || !value.isFinite) return null;
    final stored = value / widget.factor;
    return stored >= widget.min && stored <= widget.max ? stored : null;
  }

  void _submit() => _commit(_parse(_input.text) ?? _committed);

  void _onFocusChanged() {
    if (!_focus.hasFocus) _submit();
  }

  @override
  void dispose() {
    _repeat?.cancel();
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        LayoutBuilder(
          builder: (context, constraints) => Row(
            spacing: 5,
            children: [
              Expanded(
                child: Slider(
                  padding: EdgeInsets.zero,
                  min: widget.min,
                  max: widget.max,
                  divisions: widget.divisions,
                  value: _value.clamp(widget.min, widget.max),
                  label: '${_format(_value)}${widget.suffix}',
                  onChangeStart: (_) => _dragging = true,
                  onChangeEnd: (value) {
                    _dragging = false;
                    _commit(value);
                  },
                  onChanged: (value) {
                    setState(() {
                      _value = value;
                      _input.text = _format(value);
                    });
                    widget.onPreview?.call(value);
                  },
                ),
              ),
              if (constraints.maxWidth >= 230) _stepper(-1),
              SizedBox(
                width: 82,
                child: Semantics(
                  label: widget.label,
                  child: TextField(
                    focusNode: _focus,
                    controller: _input,
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.labelMedium,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(8),
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: glassInput(
                      context,
                      InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(7),
                        ),
                        suffixText: widget.suffix.isEmpty
                            ? null
                            : widget.suffix,
                      ),
                    ),
                    onSubmitted: (_) => _submit(),
                    onChanged: (input) {
                      if (_parse(input) case final value?) {
                        setState(() => _value = value);
                        widget.onPreview?.call(value);
                      }
                    },
                  ),
                ),
              ),
              if (constraints.maxWidth >= 230) _stepper(1),
            ],
          ),
        ),
        if (widget.preview case final preview?) preview(context, _value),
      ],
    );
  }
}
