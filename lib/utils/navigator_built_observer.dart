import 'dart:async';

import 'package:flutter/widgets.dart';

class NavigatorBuiltObserver extends NavigatorObserver {
  final _built = Completer<NavigatorState>();

  /// Completes with the navigator once it shows its first route.
  Future<NavigatorState> get built => _built.future;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    final navigator = this.navigator;
    if (navigator != null && !_built.isCompleted) _built.complete(navigator);
  }
}
