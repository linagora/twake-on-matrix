import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/exception/call/call_exception.dart';
import 'package:twake_chat/domain/model/call/call_participant.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/call/call_controller.dart';
import 'package:twake_chat/pages/call/call_lobby.dart';
import 'package:twake_chat/pages/call/call_state.dart';
import 'package:twake_chat/pages/call/call_control.dart';
import 'package:twake_chat/pages/call/call_tile.dart';
import 'package:twake_chat/pages/call/mini/mini_call_controller.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

/// The call of a room (DECISION.md D15): before it, in it, or why it failed.
class CallScreen extends ConsumerStatefulWidget {
  const CallScreen({
    required this.roomId,
    required this.title,
    this.avatarUrl,
    super.key,
  });

  final String roomId;
  final String title;
  final Uri? avatarUrl;

  static Future<void> open(
    BuildContext context, {
    required String roomId,
    required String title,
    Uri? avatarUrl,
  }) {
    ProviderScope.containerOf(
      context,
      listen: false,
    ).read(miniCallControllerProvider.notifier).expand(roomId);
    return Navigator.of(
      context,
    ).push(route(roomId: roomId, title: title, avatarUrl: avatarUrl));
  }

  static Route<void> route({
    required String roomId,
    required String title,
    Uri? avatarUrl,
  }) => MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) =>
        CallScreen(roomId: roomId, title: title, avatarUrl: avatarUrl),
  );

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen> {
  late final CallController _calls;
  late final MiniCallController _mini;
  var _isClosing = false;

  void _join() => unawaited(_calls.switchTo(widget.roomId, isVideo: false));

  void _minimize() =>
      _mini.minimizeOrLeave(roomId: widget.roomId, title: widget.title);

  bool _isThisRoom(CallState state) => switch (state) {
    CallIdle() => false,
    CallConnecting(:final roomId) ||
    CallConnected(:final roomId) ||
    CallFailed(:final roomId) => roomId == widget.roomId,
  };

  bool _wasInThisCall(CallState? state) => switch (state) {
    CallConnecting(:final roomId) ||
    CallConnected(:final roomId) => roomId == widget.roomId,
    _ => false,
  };

  @override
  void initState() {
    super.initState();
    _calls = ref.read(callControllerProvider.notifier);
    _mini = ref.read(miniCallControllerProvider.notifier);
  }

  @override
  void dispose() {
    // DECISION.md D47: a route removed without a pop minimizes its call too.
    if (!_isClosing) {
      final mini = _mini;
      final roomId = widget.roomId;
      final title = widget.title;
      scheduleMicrotask(
        () => mini.minimizeOrLeave(roomId: roomId, title: title),
      );
    }
    super.dispose();
  }

  /// Another route may cover this one when the call ends.
  void _close() {
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    if (route == null || route.isCurrent) {
      navigator.pop();
    } else {
      navigator.removeRoute(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(callControllerProvider, (previous, next) {
      if (_wasInThisCall(previous) && next is CallIdle && !_isClosing) {
        _isClosing = true;
        _close();
      }
    });
    final state = ref.watch(callControllerProvider);
    final shown = _isThisRoom(state) ? state : const CallState.idle();
    final l10n = L10n.of(context)!;
    final textStyle = LinagoraTextStyle.material();
    final onDark = LinagoraSysColors.material().onPrimary;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) return;
        _isClosing = true;
        _minimize();
      },
      child: Scaffold(
        backgroundColor: LinagoraRefColors.material().neutral[10],
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: onDark,
          leading: shown is CallConnected
              ? IconButton(
                  key: const Key('call-minimize'),
                  tooltip: l10n.callMinimize,
                  color: onDark,
                  icon: const Icon(Icons.keyboard_arrow_down),
                  onPressed: () => unawaited(Navigator.of(context).maybePop()),
                )
              : CloseButton(color: onDark),
          systemOverlayStyle: SystemUiOverlayStyle.light,
          // The lobby shows the room under its avatar.
          title: shown is CallIdle
              ? null
              : Text(
                  widget.title,
                  style: textStyle.titleMedium.copyWith(color: onDark),
                  overflow: TextOverflow.ellipsis,
                ),
        ),
        body: SafeArea(
          child: switch (shown) {
            CallIdle() => CallLobby(
              roomId: widget.roomId,
              title: widget.title,
              avatarUrl: widget.avatarUrl,
              onJoin: _join,
            ),
            CallConnecting() => _CallMessage(
              text: l10n.callConnecting,
              action: const CircularProgressIndicator(),
            ),
            CallFailed(:final error) => _CallMessage(
              text: _describe(l10n, error),
              action: FilledButton(
                key: const Key('call-retry'),
                onPressed: _join,
                child: Text(l10n.callRetry),
              ),
            ),
            CallConnected(:final participants, :final isSpeakerOn) =>
              _CallStage(participants: participants, isSpeakerOn: isSpeakerOn),
          },
        ),
      ),
    );
  }

  static String _describe(L10n l10n, CallException error) => switch (error) {
    CallServiceUnavailableException() => l10n.callErrorNoService,
    CallNoPermissionException() => l10n.callErrorNoPermission,
    CallRoomNotFoundException() ||
    CallNoClientException() => l10n.callErrorRoomNotFound,
    CallTokenFailedException() => l10n.callErrorTokenFailed,
    CallMembershipFailedException() => l10n.callErrorMembershipFailed,
    CallConnectionFailedException() => l10n.callErrorConnectionFailed,
    CallMediaFailedException() => l10n.callErrorMediaFailed,
    CallEncryptionTurnedOnException() => l10n.callErrorEncryptionTurnedOn,
    CallDeclinedException() => l10n.callDeclined,
  };
}

class _CallMessage extends StatelessWidget {
  const _CallMessage({required this.action, this.text});

  final String? text;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final text = this.text;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (text != null) ...[
              Text(
                text,
                textAlign: TextAlign.center,
                style: LinagoraTextStyle.material().bodyLarge.copyWith(
                  color: LinagoraSysColors.material().onPrimary,
                ),
              ),
              const SizedBox(height: 24),
            ],
            action,
          ],
        ),
      ),
    );
  }
}

class _CallStage extends ConsumerWidget {
  const _CallStage({required this.participants, required this.isSpeakerOn});

  final List<CallParticipant> participants;
  final bool isSpeakerOn;

  static const _controlGap = 16.0;

  static Future<void> _change(
    BuildContext context,
    Future<bool> Function() change, {
    required String error,
  }) async {
    if (await change() || !context.mounted) return;
    TwakeSnackBar.show(context, error);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final local = participants.where((participant) => participant.isLocal);
    final isMicrophoneOn = local.any((p) => p.isMicrophoneOn);
    final isCameraOn = local.any((p) => p.isCameraOn);
    final danger = LinagoraSysColors.material().error;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final participant in participants)
                  CallTile(participant: participant),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CallControl(
                key: const Key('call-microphone'),
                label: l10n.callMicrophone,
                icon: isMicrophoneOn ? Icons.mic : Icons.mic_off,
                color: isMicrophoneOn ? null : danger,
                isSelected: isMicrophoneOn,
                onPressed: () => unawaited(
                  _change(
                    context,
                    () => ref
                        .read(callControllerProvider.notifier)
                        .setMicrophone(isOn: !isMicrophoneOn),
                    error: l10n.callErrorMicrophoneChange,
                  ),
                ),
              ),
              const SizedBox(width: _controlGap),
              CallControl(
                key: const Key('call-camera'),
                label: l10n.callCamera,
                icon: isCameraOn ? Icons.videocam : Icons.videocam_off,
                isSelected: isCameraOn,
                onPressed: () => unawaited(
                  _change(
                    context,
                    () => ref
                        .read(callControllerProvider.notifier)
                        .setCamera(isOn: !isCameraOn),
                    error: l10n.callErrorCameraChange,
                  ),
                ),
              ),
              const SizedBox(width: _controlGap),
              CallControl(
                key: const Key('call-speaker'),
                label: l10n.callSpeaker,
                icon: Icons.volume_up,
                color: isSpeakerOn
                    ? LinagoraSysColors.material().primary
                    : null,
                isSelected: isSpeakerOn,
                onPressed: () => unawaited(
                  ref
                      .read(callControllerProvider.notifier)
                      .setSpeaker(isOn: !isSpeakerOn),
                ),
              ),
              const SizedBox(width: _controlGap),
              CallControl(
                key: const Key('call-leave'),
                label: l10n.callLeave,
                icon: Icons.call_end,
                color: danger,
                onPressed: () => unawaited(
                  ref.read(callControllerProvider.notifier).leave(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
