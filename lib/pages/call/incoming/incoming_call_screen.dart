import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/data/app_update/forced_store_update.provider.dart';
import 'package:twake_chat/domain/model/call/call_ring.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/call/call_screen.dart';
import 'package:twake_chat/pages/call/incoming/incoming_call_controller.dart';
import 'package:twake_chat/presentation/extensions/call_ring_extension.dart';
import 'package:twake_chat/utils/android_call_screen.dart';
import 'package:twake_chat/utils/call_ring_notification.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';

/// A call that rang from a notification, full screen and over the lock screen
/// on Android, until it is answered, declined or stops ringing (DECISION.md
/// D41).
class IncomingCallScreen extends ConsumerStatefulWidget {
  const IncomingCallScreen({
    required this.ring,
    this.isAnswered = false,
    super.key,
  });

  final CallRing ring;

  /// Answered from the notification: joins at once.
  final bool isAnswered;

  static Future<void> open(
    NavigatorState navigator,
    CallRing ring, {
    bool isAnswered = false,
  }) async {
    // Held before the push: behind the lock screen no frame is drawn, so the
    // screen cannot build first.
    await AndroidCallScreen.holdOverLock();
    final Future<void> popped;
    try {
      popped = navigator.push(
        _RingRoute(
          builder: (_) =>
              IncomingCallScreen(ring: ring, isAnswered: isAnswered),
        ),
      );
    } catch (_) {
      unawaited(AndroidCallScreen.releaseOverLock());
      rethrow;
    }
    await popped;
  }

  @override
  ConsumerState<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _RingRoute extends MaterialPageRoute<void> {
  _RingRoute({required super.builder}) : super(fullscreenDialog: true);

  @override
  void dispose() {
    unawaited(AndroidCallScreen.releaseOverLock());
    super.dispose();
  }
}

class _IncomingCallScreenState extends ConsumerState<IncomingCallScreen> {
  static const _avatarSize = 96.0;

  Timer? _lapse;
  late final ProviderSubscription<AsyncValue<List<CallRing>>> _rings;
  late final ProviderSubscription<String?> _answers;
  var _hasSynced = false;
  var _isClosing = false;

  CallRing get _ring => widget.ring;

  @override
  void initState() {
    super.initState();
    _lapse = Timer(_ring.expiresAt.difference(DateTime.now()), _close);
    _hasSynced = _isRinging(ref.read(callRingsProvider)) ?? false;
    _rings = ref.listenManual(callRingsProvider, (_, rings) {
      final isRinging = _isRinging(rings);
      if (isRinging == true) _hasSynced = true;
      // Answered elsewhere, declined on another device, or the caller left.
      if (isRinging == false && _hasSynced) _close();
    });
    // Its notification still offers to answer.
    _answers = ref.listenManual(ringAnswerControllerProvider, (_, ringId) {
      if (ringId == _ring.eventId) unawaited(_answer());
    });
    // This screen owns the ring while it shows; not while the tree builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(incomingCallControllerProvider.notifier).take(_ring);
      if (widget.isAnswered) unawaited(_answer());
    });
  }

  bool? _isRinging(AsyncValue<List<CallRing>> rings) =>
      rings.value?.any((ring) => ring.eventId == _ring.eventId);

  @override
  void dispose() {
    _lapse?.cancel();
    _rings.close();
    _answers.close();
    unawaited(CallRingNotification.cancel(_ring.eventId));
    super.dispose();
  }

  void _close() {
    if (_isClosing || !mounted) return;
    _isClosing = true;
    // Another ring may show above this one.
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    if (route == null || route.isCurrent) {
      navigator.pop();
    } else {
      navigator.removeRoute(route);
    }
  }

  Future<void> _answer() async {
    // The call leaves the lock screen: under it are the chats.
    if (PlatformInfos.isAndroid && !await AndroidCallScreen.unlock()) return;
    if (_isClosing || !mounted) return;
    // The update gate covers the app: the call would run out of sight.
    if (ref.read(forcedStoreUpdateProvider).value != null) return _close();
    _isClosing = true;
    ref.read(incomingCallControllerProvider.notifier).answerRing(_ring);
    final call = CallScreen.route(
      context,
      roomId: _ring.room.id,
      title: _ring.roomName ?? _ring.room.id,
    );
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    if (route == null || route.isCurrent) {
      unawaited(navigator.pushReplacement(call));
    } else {
      navigator.replace(oldRoute: route, newRoute: call);
    }
  }

  void _decline() {
    unawaited(
      ref.read(incomingCallControllerProvider.notifier).declineRing(_ring),
    );
    _close();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final colors = LinagoraSysColors.material();
    final textStyle = LinagoraTextStyle.material();
    final name = _ring.callerLabel;
    return PopScope(
      canPop: false,
      child: Scaffold(
        key: const Key('incoming-call-screen'),
        backgroundColor: LinagoraRefColors.material().neutral[10],
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(LinagoraSpacing.base * 3),
            child: Column(
              children: [
                const Spacer(),
                Avatar(
                  mxContent: _ring.avatarUrl,
                  name: name,
                  size: _avatarSize,
                ),
                const SizedBox(height: LinagoraSpacing.base * 2),
                Text(
                  name,
                  textAlign: TextAlign.center,
                  style: textStyle.headlineSmall.copyWith(
                    color: colors.onPrimary,
                  ),
                ),
                const SizedBox(height: LinagoraSpacing.base),
                Text(
                  _ring.ringText(l10n),
                  textAlign: TextAlign.center,
                  style: textStyle.bodyLarge.copyWith(color: colors.onPrimary),
                ),
                const Spacer(flex: 2),
                _RingActions(
                  onDecline: _decline,
                  onAnswer: () => unawaited(_answer()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingActions extends StatelessWidget {
  const _RingActions({required this.onDecline, required this.onAnswer});

  final VoidCallback onDecline;
  final VoidCallback onAnswer;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final colors = LinagoraSysColors.material();
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _RingAction(
          key: const Key('decline-call'),
          label: l10n.callDecline,
          icon: Icons.call_end,
          color: colors.error,
          onPressed: onDecline,
        ),
        _RingAction(
          key: const Key('answer-call'),
          label: l10n.callAnswer,
          icon: Icons.call,
          color: colors.success,
          onPressed: onAnswer,
        ),
      ],
    );
  }
}

class _RingAction extends StatelessWidget {
  const _RingAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.onPressed,
    super.key,
  });

  static const _size = 72.0;

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final onColor = LinagoraSysColors.material().onPrimary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: _size,
          child: IconButton.filled(
            tooltip: label,
            onPressed: onPressed,
            icon: Icon(icon),
            style: IconButton.styleFrom(
              backgroundColor: color,
              foregroundColor: onColor,
            ),
          ),
        ),
        const SizedBox(height: LinagoraSpacing.base),
        Text(
          label,
          style: LinagoraTextStyle.material().bodyMedium.copyWith(
            color: onColor,
          ),
        ),
      ],
    );
  }
}
