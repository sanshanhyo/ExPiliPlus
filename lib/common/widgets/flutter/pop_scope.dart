// Copyright 2014 The Flutter Authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// ignore_for_file: prefer_initializing_formals

import 'package:material_ui/material_ui.dart' hide PopScope;
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_navigation/src/extension_navigation.dart';

abstract class PopScopeState<T extends StatefulWidget> extends State<T>
    implements PopEntry<Object> {
  ModalRoute<dynamic>? _route;

  @override
  void onPopInvoked(bool didPop) {}

  @override
  late final ValueNotifier<bool> canPopNotifier;

  bool get initCanPop => true;
  bool get useLocalRoute => false;

  @override
  void initState() {
    super.initState();
    canPopNotifier = ValueNotifier<bool>(initCanPop);
    if (!useLocalRoute) {
      _registerRoute(Get.routing.route as ModalRoute);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (useLocalRoute) {
      _registerRoute(ModalRoute.of(context));
    }
  }

  void _registerRoute(ModalRoute<dynamic>? route) {
    if (identical(route, _route)) return;
    _route?.unregisterPopEntry(this);
    _route = route;
    _route?.registerPopEntry(this);
  }

  @override
  void dispose() {
    _route?.unregisterPopEntry(this);
    _route = null;
    canPopNotifier.dispose();
    super.dispose();
  }
}

// ignore: camel_case_types
typedef popScope = PopScope;

class PopScope extends StatefulWidget {
  const PopScope({
    super.key,
    required this.child,
    this.canPop = true,
    this.useLocalRoute = false,
    required this.onPopInvokedWithResult,
  });

  final Widget child;

  final PopInvokedWithResultCallback<Object> onPopInvokedWithResult;

  final bool canPop;
  final bool useLocalRoute;

  @override
  State<PopScope> createState() => _PopScopeState();
}

class _PopScopeState<T extends PopScope> extends PopScopeState<T> {
  @override
  bool get initCanPop => widget.canPop;

  @override
  bool get useLocalRoute => widget.useLocalRoute;

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {
    widget.onPopInvokedWithResult(didPop, result);
  }

  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);
    canPopNotifier.value = widget.canPop;
    if (oldWidget.useLocalRoute != widget.useLocalRoute) {
      _registerRoute(
        useLocalRoute
            ? ModalRoute.of(context)
            : Get.routing.route as ModalRoute,
      );
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
