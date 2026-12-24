import 'package:flutter/widgets.dart';

mixin SingleActionMixin<T extends StatefulWidget> on State<T> {
  bool _isRunning = false;

  VoidCallback? guard(Future<void> Function() action) =>
      _isRunning ? null : () => _run(action);

  Future<void> _run(Future<void> Function() action) async {
    if (_isRunning) return;
    setState(() => _isRunning = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }
}
