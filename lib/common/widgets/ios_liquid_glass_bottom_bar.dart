import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const _viewType = 'expiliplus/liquid_glass_bottom_bar';
const _barHeight = 56.0;

class IosLiquidGlassBottomBar extends StatefulWidget {
  const IosLiquidGlassBottomBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.showSearch,
    required this.searchLabel,
    required this.onSearch,
    required this.badgeCount,
    required this.badgeDot,
    required this.fallback,
  }) : assert(destinations.length > 0),
       assert(selectedIndex >= 0 && selectedIndex < destinations.length);

  final List<({String id, String label})> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final bool showSearch;
  final String searchLabel;
  final VoidCallback onSearch;
  final int badgeCount;
  final bool badgeDot;
  final Widget fallback;

  @override
  State<IosLiquidGlassBottomBar> createState() =>
      _IosLiquidGlassBottomBarState();
}

class _IosLiquidGlassBottomBarState extends State<IosLiquidGlassBottomBar> {
  late final Future<bool> _supported = _checkSupport();
  bool _failed = false;

  Future<bool> _checkSupport() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return false;
    try {
      return await const MethodChannel(
            _viewType,
          ).invokeMethod<bool>('isSupported') ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  void _onSelect(String id) {
    final index = widget.destinations.indexWhere((item) => item.id == id);
    if (index >= 0) widget.onDestinationSelected(index);
  }

  void _onFailure() {
    if (mounted && !_failed) setState(() => _failed = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_failed || MediaQuery.isTabletOf(context)) return widget.fallback;
    return FutureBuilder<bool>(
      future: _supported,
      builder: (context, snapshot) {
        if (snapshot.data != true) return widget.fallback;
        final theme = Theme.of(context);
        final padding = MediaQuery.viewPaddingOf(context);
        final state = <String, Object>{
          'items': [
            for (final item in widget.destinations)
              {'id': item.id, 'label': item.label},
          ],
          'selectedId': widget.destinations[widget.selectedIndex].id,
          'badgeCount': widget.badgeCount,
          'badgeDot': widget.badgeDot,
          'showSearch': widget.showSearch,
          'searchLabel': widget.searchLabel,
          'isDark': theme.brightness == Brightness.dark,
          'selectedColor': theme.colorScheme.primary.toARGB32(),
          'textScale':
              MediaQuery.textScalerOf(
                context,
              ).clamp(maxScaleFactor: 1.3).scale(12) /
              12,
        };
        return Padding(
          padding: EdgeInsets.fromLTRB(
            padding.left + 16,
            0,
            padding.right + 16,
            padding.bottom + 8,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final searchSpace = widget.showSearch ? _barHeight + 12 : 0.0;
              final tabsWidth = math.min(
                widget.destinations.length * 86.0,
                math.max(0.0, constraints.maxWidth - searchSpace),
              );
              return Align(
                heightFactor: 1,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.showSearch) ...[
                      SizedBox(
                        key: const ValueKey('search'),
                        width: _barHeight,
                        height: _barHeight,
                        child: _LiquidGlassView(
                          key: const ValueKey('search'),
                          role: 'search',
                          state: state,
                          onSelect: _onSelect,
                          onSearch: widget.onSearch,
                          onFailure: _onFailure,
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    SizedBox(
                      key: const ValueKey('tabs'),
                      width: tabsWidth,
                      height: _barHeight,
                      child: _LiquidGlassView(
                        key: const ValueKey('tabs'),
                        role: 'tabs',
                        state: state,
                        onSelect: _onSelect,
                        onSearch: widget.onSearch,
                        onFailure: _onFailure,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _LiquidGlassView extends StatefulWidget {
  const _LiquidGlassView({
    super.key,
    required this.role,
    required this.state,
    required this.onSelect,
    required this.onSearch,
    required this.onFailure,
  });

  final String role;
  final Map<String, Object> state;
  final ValueChanged<String> onSelect;
  final VoidCallback onSearch;
  final VoidCallback onFailure;

  @override
  State<_LiquidGlassView> createState() => _LiquidGlassViewState();
}

class _LiquidGlassViewState extends State<_LiquidGlassView> {
  MethodChannel? _channel;

  void _onPlatformViewCreated(int id) {
    if (!mounted) return;
    _channel = MethodChannel('$_viewType/$id')
      ..setMethodCallHandler((call) async {
        if (!mounted) return;
        if (call.method == 'select' && widget.role == 'tabs') {
          if (call.arguments case final String id) widget.onSelect(id);
        } else if (call.method == 'search' && widget.role == 'search') {
          widget.onSearch();
        }
      });
    _updateNative();
  }

  @override
  void didUpdateWidget(covariant _LiquidGlassView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateNative();
  }

  Future<void> _updateNative() async {
    try {
      await _channel?.invokeMethod<void>('update', widget.state);
    } on MissingPluginException {
      if (mounted) widget.onFailure();
    } on PlatformException {
      if (mounted) widget.onFailure();
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => UiKitView(
    viewType: _viewType,
    creationParams: {'role': widget.role, ...widget.state},
    creationParamsCodec: const StandardMessageCodec(),
    onPlatformViewCreated: _onPlatformViewCreated,
  );
}
