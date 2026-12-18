import 'dart:async';

import 'package:collection/collection.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/call/usecases/join_call_usecase.provider.dart';
import 'package:twake_chat/domain/call/usecases/leave_call_usecase.dart';
import 'package:twake_chat/domain/call/usecases/leave_call_usecase.provider.dart';
import 'package:twake_chat/domain/call/usecases/set_call_camera_usecase.provider.dart';
import 'package:twake_chat/domain/call/usecases/set_call_media_usecase.provider.dart';
import 'package:twake_chat/domain/call/usecases/set_call_speaker_usecase.provider.dart';
import 'package:twake_chat/domain/call/usecases/watch_call_ring_declined_usecase.provider.dart';
import 'package:twake_chat/domain/call/usecases/watch_call_participants_usecase.provider.dart';
import 'package:twake_chat/domain/call/usecases/watch_call_room_encrypted_usecase.provider.dart';
import 'package:twake_chat/domain/exception/call/call_exception.dart';
import 'package:twake_chat/domain/model/call/call_cancellation.dart';
import 'package:twake_chat/domain/model/call/call_models.dart';
import 'package:twake_chat/domain/model/call/call_participant.dart';
import 'package:twake_chat/domain/model/extensions/homeserver_summary_extensions.dart';
import 'package:twake_chat/pages/call/call_state.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/utils/logging/log_orchestrator.dart';
import 'package:twake_chat/utils/logging/log_types.dart';

part 'call_controller.g.dart';

/// The one call this device is in, whichever screen shows it.
@Riverpod(keepAlive: true)
class CallController extends _$CallController {
  static const _cleanupWait = Duration(seconds: 10);

  StreamSubscription<List<CallParticipant>>? _participants;
  StreamSubscription<void>? _encryption;
  StreamSubscription<void>? _declined;
  // Read at join: after an account switch it still holds the joining client.
  LeaveCallUseCase? _leaveCall;
  Future<void>? _cleanup;
  Future<void>? _joining;
  var _cancellation = CallCancellation();
  var _ring = true;
  ({String roomId, CallCancellation cancellation})? _switch;

  bool get _isLeaveRequested => _cancellation.isCancelled;

  @override
  CallState build() {
    ref.onDispose(() {
      unawaited(
        _participants?.cancel().catchError(
          (Object error, StackTrace stackTrace) =>
              _log('participants cancel failed', error, stackTrace),
        ),
      );
      unawaited(_encryption?.cancel());
      unawaited(_declined?.cancel());
    });
    // A call belongs to the account that joined it.
    ref.listen(activeMatrixClientProvider, (_, _) => unawaited(leave()));
    return const CallState.idle();
  }

  Future<void> join(String roomId, {required bool isVideo, bool ring = true}) {
    if (state is CallConnecting || state is CallConnected) {
      return Future.value();
    }
    final joining = _join(roomId, isVideo: isVideo, ring: ring);
    _joining = joining;
    return joining.whenComplete(() {
      if (identical(_joining, joining)) _joining = null;
    });
  }

  /// Leaves the call of this device, waits for a connecting one to be
  /// cancelled, then joins [roomId]. Does nothing while already in [roomId]
  /// and not leaving it. A leave, a later switch or [leaveRoom] of [roomId]
  /// drops it while it waits.
  Future<void> switchTo(
    String roomId, {
    required bool isVideo,
    bool ring = true,
  }) async {
    if (state
        case CallConnecting(roomId: final current) ||
            CallConnected(roomId: final current)
        when current == roomId && !_isLeaveRequested) {
      return;
    }
    final joining = _joining;
    // The leave is immediate for the state; its membership ends behind it.
    unawaited(_leaveCurrent());
    _switch?.cancellation.cancel();
    final cancellation = CallCancellation();
    _switch = (roomId: roomId, cancellation: cancellation);
    await joining;
    if (!ref.mounted || cancellation.isCancelled) return;
    _switch = null;
    await join(roomId, isVideo: isVideo, ring: ring);
  }

  bool isSwitchingTo(String roomId) => _switch?.roomId == roomId;

  bool? ringOf(String roomId) => switch (state) {
    CallConnecting(roomId: final current) ||
    CallConnected(roomId: final current) ||
    CallFailed(roomId: final current) when current == roomId => _ring,
    _ => null,
  };

  Future<void> _join(
    String roomId, {
    required bool isVideo,
    required bool ring,
  }) async {
    _start(roomId);
    _ring = ring;
    try {
      final room = await _execute(roomId, isVideo: isVideo, ring: ring);
      if (ref.mounted) await _onJoined(roomId, room, isVideo: isVideo);
    } catch (error, stackTrace) {
      _onJoinFailed(roomId, error, stackTrace);
      // A bug, not a failure of the call: it must reach the crash reports.
      if (error is Error) rethrow;
    }
  }

  void _start(String roomId) {
    _cancellation = CallCancellation();
    state = CallState.connecting(roomId: roomId);
    _leaveCall = ref.read(leaveCallUseCaseProvider);
  }

  Future<CallRoomInfo?> _execute(
    String roomId, {
    required bool isVideo,
    required bool ring,
  }) async {
    final joinCall = ref.read(joinCallUseCaseProvider);
    final serviceUrl = ref
        .read(loginHomeserverSummaryProvider)
        ?.callTokenServiceUrl;
    // The previous call must not disconnect the media of this one; a
    // homeserver that never answers its leave must not hold this call.
    await _cleanup?.timeout(_cleanupWait, onTimeout: () {});
    if (!ref.mounted) return null;
    return joinCall.execute(
      roomId: roomId,
      serviceUrl: serviceUrl,
      isVideo: isVideo,
      ring: ring,
      cancellation: _cancellation,
    );
  }

  void _onJoinFailed(String roomId, Object error, StackTrace stackTrace) {
    _log('join failed', error, stackTrace);
    if (!ref.mounted) return;
    state = _isLeaveRequested
        ? const CallState.idle()
        : CallState.failed(roomId: roomId, error: _typed(error));
  }

  static void _log(String message, Object error, StackTrace? stackTrace) =>
      LogOrchestrator().log(
        LogEntry(
          message: 'CallController: $message',
          level: LogLevel.warn,
          error: error,
          stackTrace: stackTrace,
        ),
      );

  Future<void> _onJoined(
    String roomId,
    CallRoomInfo? room, {
    required bool isVideo,
  }) async {
    if (room == null) {
      state = const CallState.idle();
      return;
    }
    state = CallState.connected(
      roomId: roomId,
      isDirect: room.isDirect,
      isSpeakerOn: isVideo && !room.isVoiceRoom,
    );
    _participants = ref
        .read(watchCallParticipantsUseCaseProvider)
        .execute(roomId)
        .listen(_onParticipants, onError: _onMediaLost);
    // DECISION.md D14: a call in the clear ends once its room is encrypted.
    _encryption = ref
        .read(watchCallRoomEncryptedUseCaseProvider)
        .execute(roomId)
        .listen((_) {
          if (room.isEncrypted) return;
          _endWith(const CallEncryptionTurnedOnException());
        }, onError: _onEncryptionWatchFailed);
    // A group call goes on when someone declines it.
    if (room.isDirect) {
      _declined = ref
          .read(watchCallRingDeclinedUseCaseProvider)
          .execute(roomId)
          .listen((_) => _onDeclined());
    }
    if (_isLeaveRequested) await _leaveCurrent();
  }

  static CallException _typed(Object error) => error is CallException
      ? error
      : CallConnectionFailedException(cause: error);

  void _onParticipants(List<CallParticipant> participants) {
    final current = state;
    if (current is! CallConnected) return;
    state = current.copyWith(participants: participants);
    // DECISION.md D14: a direct call ends when the other person leaves.
    if (!current.isDirect) return;
    if (_hasOtherUser(current.participants) && !_hasOtherUser(participants)) {
      unawaited(_leaveCurrent());
    }
  }

  static bool _hasOtherUser(List<CallParticipant> participants) {
    final me = participants.firstWhereOrNull((p) => p.isLocal)?.userId;
    return participants.any((p) => p.userId != me);
  }

  void _onDeclined() {
    final current = state;
    if (current is! CallConnected || _hasOtherUser(current.participants)) {
      return;
    }
    _endWith(const CallDeclinedException());
  }

  void _endWith(CallException error) {
    final current = state;
    if (current is! CallConnected) return;
    unawaited(
      _end(
        current,
        then: CallState.failed(roomId: current.roomId, error: error),
      ),
    );
  }

  void _onEncryptionWatchFailed(Object error, StackTrace stackTrace) {
    _log('encryption watch failed', error, stackTrace);
    _endWith(_typed(error));
  }

  void _onMediaLost(Object error, StackTrace stackTrace) {
    _log('media lost', error, stackTrace);
    final current = state;
    if (current is! CallConnected) return;
    unawaited(
      _end(
        current,
        then: CallState.failed(roomId: current.roomId, error: _typed(error)),
      ),
    );
  }

  /// Hanging up is immediate for the user; the membership ends behind it.
  Future<void> leave() {
    _switch?.cancellation.cancel();
    _switch = null;
    return _leaveCurrent();
  }

  Future<void> leaveAndWait() async {
    final joining = _joining;
    try {
      await (() async {
        await leave();
        await joining;
        await _cleanup;
      }()).timeout(_cleanupWait, onTimeout: () {});
    } catch (error, stackTrace) {
      _log('leave and wait failed', error, stackTrace);
    }
  }

  Future<void> _leaveCurrent() async {
    final current = state;
    if (current is CallConnecting) {
      _cancellation.cancel();
      return;
    }
    if (current is! CallConnected) return;
    await _end(current, then: const CallState.idle());
  }

  /// Leaves only if the call of this device is in [roomId].
  Future<void> leaveRoom(String roomId) async {
    if (state case CallFailed(roomId: final failed) when failed == roomId) {
      _ring = true;
    }
    if (_switch case (
      roomId: final waiting,
      :final cancellation,
    ) when waiting == roomId) {
      cancellation.cancel();
      _switch = null;
    }
    final roomInCall = switch (state) {
      CallConnecting(:final roomId) || CallConnected(:final roomId) => roomId,
      _ => null,
    };
    if (roomInCall == roomId) await _leaveCurrent();
  }

  Future<void> _end(CallConnected current, {required CallState then}) {
    final LeaveCallUseCase leaveCall =
        _leaveCall ?? ref.read(leaveCallUseCaseProvider);
    _leaveCall = null;
    unawaited(
      _participants?.cancel().catchError(
        (Object error, StackTrace stackTrace) =>
            _log('participants cancel failed', error, stackTrace),
      ),
    );
    _participants = null;
    unawaited(_encryption?.cancel());
    _encryption = null;
    unawaited(_declined?.cancel());
    _declined = null;
    state = then;
    return _cleanup = () async {
      try {
        await leaveCall.execute(current.roomId);
      } on Exception catch (error, stackTrace) {
        // The delayed leave of the homeserver ends the membership.
        _log('leave failed', error, stackTrace);
      }
    }();
  }

  /// False when the device refused the change.
  Future<bool> setMicrophone({required bool isOn}) async {
    if (state is! CallConnected) return false;
    try {
      await ref.read(setCallMediaUseCaseProvider).execute(isMicrophoneOn: isOn);
      return true;
    } on CallException {
      return false;
    }
  }

  /// False when the device refused the change.
  Future<bool> setCamera({required bool isOn}) async {
    if (state is! CallConnected) return false;
    final call = _cancellation;
    try {
      await ref.read(setCallCameraUseCaseProvider).execute(isOn: isOn);
    } on CallException {
      return false;
    }
    if (!ref.mounted || call != _cancellation) return true;
    final current = state;
    if (current is! CallConnected || current.isSpeakerChosen) return true;
    await _setSpeaker(isOn: isOn, isForced: false);
    return true;
  }

  Future<void> setSpeaker({required bool isOn}) =>
      _setSpeaker(isOn: isOn, isForced: true);

  /// Best effort, as the audio route of LiveKit.
  Future<void> _setSpeaker({required bool isOn, required bool isForced}) async {
    if (state is! CallConnected) return;
    final call = _cancellation;
    await ref
        .read(setCallSpeakerUseCaseProvider)
        .execute(isOn: isOn, isForced: isForced);
    if (!ref.mounted || call != _cancellation) return;
    final current = state;
    if (current is! CallConnected) return;
    // An explicit choice made meanwhile wins over the camera's.
    if (!isForced && current.isSpeakerChosen) return;
    state = current.copyWith(
      isSpeakerOn: isOn,
      isSpeakerChosen: current.isSpeakerChosen || isForced,
    );
  }
}
