import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/pages/call/call_controller.dart';
import 'package:twake_chat/pages/call/call_state.dart';
import 'package:twake_chat/pages/call/mini/mini_call_state.dart';

part 'mini_call_controller.g.dart';

/// The band of a call that goes on while the user leaves its screen.
@Riverpod(keepAlive: true)
class MiniCallController extends _$MiniCallController {
  @override
  MiniCallState build() {
    ref.listen(callControllerProvider, (_, call) {
      final current = state;
      if (current is! MiniCallShown) return;
      state = switch (call) {
        CallConnected(:final roomId) when roomId == current.roomId =>
          current.copyWith(peopleCount: _peopleIn(call)),
        CallFailed(:final roomId, :final error) when roomId == current.roomId =>
          MiniCallState.failed(error: error),
        _ => const MiniCallState.hidden(),
      };
    });
    return const MiniCallState.hidden();
  }

  static int _peopleIn(CallState call) => call is CallConnected
      ? call.participants.map((device) => device.userId).toSet().length
      : 0;

  static bool _isConnectedIn(CallState call, String roomId) =>
      call is CallConnected && call.roomId == roomId;

  /// The call screen of [roomId] opens over the band of its call.
  void expand(String roomId) {
    final current = state;
    if (current is MiniCallShown && current.roomId == roomId) {
      state = const MiniCallState.hidden();
    }
  }

  /// The call screen of [roomId] closes: its call goes on in the band once
  /// connected, and is left before.
  void minimizeOrLeave({required String roomId, required String title}) {
    final call = ref.read(callControllerProvider);
    if (_isConnectedIn(call, roomId)) {
      state = MiniCallState.shown(
        roomId: roomId,
        title: title,
        peopleCount: _peopleIn(call),
      );
      return;
    }
    unawaited(ref.read(callControllerProvider.notifier).leaveRoom(roomId));
  }

  Future<void> hangUp() => ref.read(callControllerProvider.notifier).leave();
}
