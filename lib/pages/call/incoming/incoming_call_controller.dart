import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/call/usecases/decline_call_ring_usecase.provider.dart';
import 'package:twake_chat/domain/call/usecases/watch_call_rings_usecase.provider.dart';
import 'package:twake_chat/domain/exception/call/call_exception.dart';
import 'package:twake_chat/domain/model/call/call_ring.dart';
import 'package:twake_chat/pages/call/call_controller.dart';
import 'package:twake_chat/pages/call/call_state.dart';
import 'package:twake_chat/pages/call/incoming/incoming_call_state.dart';
import 'package:twake_chat/providers/do_not_disturb_provider.dart';
import 'package:twake_chat/utils/logging/log_orchestrator.dart';
import 'package:twake_chat/utils/logging/log_types.dart';

part 'incoming_call_controller.g.dart';

/// The rings of the account, on each change.
@Riverpod(keepAlive: true)
Stream<List<CallRing>> callRings(Ref ref) =>
    ref.watch(watchCallRingsUseCaseProvider).execute();

/// The call that rings this account while the app is open, until it is
/// answered or declined here or elsewhere, or its ring lapses.
@Riverpod(keepAlive: true)
class IncomingCallController extends _$IncomingCallController {
  // Answered, declined or shown full screen here, until it lapses: quiet
  // before the server says so, or before it syncs at all.
  final _handled = <String, DateTime>{};

  @override
  IncomingCallState build() {
    // Not the rings of the account left, while the new one is read.
    final rings =
        ref.watch(callRingsProvider).unwrapPrevious().value ?? const [];
    final call = ref.watch(callControllerProvider);
    final isMuted = _isMutedBy(ref.watch(activeDoNotDisturbProvider));
    final now = DateTime.now();
    _handled.removeWhere((_, expiresAt) => !expiresAt.isAfter(now));
    return isMuted ? const IncomingCallState.quiet() : _pick(rings, call);
  }

  static bool _isMutedBy(AsyncValue<bool> rule) =>
      switch (rule.unwrapPrevious()) {
        AsyncData(:final value) => value,
        AsyncError() => false,
        AsyncLoading() => true,
      };

  IncomingCallState _pick(List<CallRing> rings, CallState call) {
    final roomInCall = switch (call) {
      CallConnecting(:final roomId) || CallConnected(:final roomId) => roomId,
      _ => null,
    };
    for (final ring in rings) {
      if (_handled.containsKey(ring.eventId) || ring.room.id == roomInCall) {
        continue;
      }
      return IncomingCallState.ringing(
        ring: ring,
        isInCall: roomInCall != null,
      );
    }
    return const IncomingCallState.quiet();
  }

  /// [ring] shows elsewhere than in the banner: the banner leaves it.
  void take(CallRing ring) {
    _handled[ring.eventId] = ring.expiresAt;
    if (_isMutedBy(ref.read(activeDoNotDisturbProvider))) return;
    state = _pick(
      ref.read(callRingsProvider).value ?? const [],
      ref.read(callControllerProvider),
    );
  }

  CallRing? get _ringing => switch (state) {
    IncomingCallRinging(:final ring) => ring,
    _ => null,
  };

  /// Joins the call, audio only (DECISION.md D15), leaving the call this
  /// device is in. Gives the ring answered, null when nothing rings.
  CallRing? answer() {
    final ring = _ringing;
    if (ring != null) answerRing(ring);
    return ring;
  }

  void answerRing(CallRing ring) {
    take(ring);
    unawaited(
      ref
          .read(callControllerProvider.notifier)
          .switchTo(ring.room.id, isVideo: false),
    );
  }

  Future<void> decline() async {
    final ring = _ringing;
    if (ring != null) await declineRing(ring);
  }

  /// The ring stops here at once, sent or not: the caller is told when it
  /// can be, as in Twake Space Chat.
  Future<void> declineRing(CallRing ring) async {
    take(ring);
    try {
      await ref.read(declineCallRingUseCaseProvider).execute(ring);
    } on CallException catch (error, stackTrace) {
      LogOrchestrator().log(
        LogEntry(
          message: 'IncomingCallController: decline not sent',
          level: LogLevel.warn,
          error: error,
          stackTrace: stackTrace,
        ),
      );
    }
  }
}

/// The ring a notification answered while its full-screen screen shows: the
/// screen answers it, unlocking first.
@Riverpod(keepAlive: true)
class RingAnswerController extends _$RingAnswerController {
  @override
  String? build() => null;

  void answer(String ringId) => state = ringId;
}
