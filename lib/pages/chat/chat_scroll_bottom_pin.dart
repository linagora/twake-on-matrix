import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

class ChatScrollBottomPin {
  ChatScrollBottomPin({
    required this.scrollController,
    required this.onPinStart,
    required this.onPinEnd,
  });

  static const Duration maxDuration = Duration(milliseconds: 1200);

  final ScrollController scrollController;
  final VoidCallback onPinStart;
  final VoidCallback onPinEnd;

  Ticker? _ticker;
  bool _isScrollStartFromOwnJump = false;

  bool get isActive => _ticker != null;

  void start() {
    stop();
    if (!scrollController.hasClients) return;
    _jumpToBottom(scrollController.position);
    onPinStart();
    _ticker = Ticker(_onTick, debugLabel: 'ChatScrollBottomPin')..start();
  }

  void onScrollStart() {
    if (!_isScrollStartFromOwnJump) stop();
  }

  void stop() {
    final ticker = _ticker;
    if (ticker == null) return;
    _ticker = null;
    ticker.dispose();
    onPinEnd();
  }

  void dispose() {
    _ticker?.dispose();
    _ticker = null;
  }

  void _onTick(Duration elapsed) {
    if (elapsed >= maxDuration || !scrollController.hasClients) {
      stop();
      return;
    }
    final position = scrollController.position;
    if (position.pixels < position.maxScrollExtent) _jumpToBottom(position);
  }

  void _jumpToBottom(ScrollPosition position) {
    _isScrollStartFromOwnJump = true;
    try {
      position.jumpTo(position.maxScrollExtent);
    } finally {
      _isScrollStartFromOwnJump = false;
    }
  }
}
