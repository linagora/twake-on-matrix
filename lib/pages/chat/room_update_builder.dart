import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:twake_chat/utils/stream_extension.dart';

class RoomUpdateBuilder extends StatefulWidget {
  const RoomUpdateBuilder({
    super.key,
    required this.roomUpdates,
    required this.builder,
    this.select,
  });

  static const throttle = Duration(seconds: 1);

  final Stream<Object?> roomUpdates;

  final WidgetBuilder builder;

  final Object? Function()? select;

  @override
  State<RoomUpdateBuilder> createState() => _RoomUpdateBuilderState();
}

class _RoomUpdateBuilderState extends State<RoomUpdateBuilder> {
  StreamSubscription<bool>? _subscription;

  Object? _builtWith;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(RoomUpdateBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.roomUpdates != widget.roomUpdates) {
      _subscription?.cancel();
      _listen();
    }
  }

  void _listen() {
    _subscription = widget.roomUpdates
        .rateLimit(RoomUpdateBuilder.throttle)
        .listen((_) => _onRoomUpdate());
  }

  void _onRoomUpdate() {
    final select = widget.select;
    if (select != null && select() == _builtWith) return;
    setState(() {});
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _builtWith = widget.select?.call();
    return widget.builder(context);
  }
}
