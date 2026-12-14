import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/data/app_update/forced_store_update.provider.dart';
import 'package:twake_chat/domain/call/usecases/ensure_call_ring_push_rule_usecase.dart';
import 'package:twake_chat/domain/call/usecases/ensure_call_ring_push_rule_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/call/call_controller.dart';
import 'package:twake_chat/pages/call/call_screen.dart';
import 'package:twake_chat/pages/call/call_state.dart';
import 'package:twake_chat/pages/call/incoming/incoming_call_banner.dart';
import 'package:twake_chat/pages/call/incoming/incoming_call_controller.dart';
import 'package:twake_chat/pages/call/incoming/incoming_call_state.dart';
import 'package:twake_chat/pages/call/mini/mini_call_controller.dart';
import 'package:twake_chat/pages/call/mini/mini_call_state.dart';
import 'package:twake_chat/utils/android_call_screen.dart';
import 'package:twake_chat/utils/call_ring_notification.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/platform_infos.dart';

/// Shows the call that rings over the app, and rings, except during another
/// call (Twake Space Chat D106). Calls open on [callNavigatorKey], above
/// [child] and so above its app lock.
class IncomingCallHost extends ConsumerStatefulWidget {
  const IncomingCallHost({
    required this.navigatorKey,
    required this.callNavigatorKey,
    required this.backButtonDispatcher,
    required this.child,
    this.callObservers = const [],
    this.createPlayer = AudioPlayer.new,
    super.key,
  });

  static const ringAsset = 'assets/sounds/call_ring.m4a';

  /// Android rings it as a ringtone, so the ringer mode and Do Not Disturb
  /// apply. iOS has no such attribute: the app sets no audio session
  /// category, and the default one follows the silent switch.
  static const ringAttributes = AndroidAudioAttributes(
    contentType: AndroidAudioContentType.sonification,
    usage: AndroidAudioUsage.notificationRingtone,
  );

  final GlobalKey<NavigatorState> navigatorKey;
  final GlobalKey<NavigatorState> callNavigatorKey;
  final BackButtonDispatcher backButtonDispatcher;
  final List<NavigatorObserver> callObservers;
  final Widget child;
  final AudioPlayer Function({bool androidApplyAudioAttributes}) createPlayer;

  @override
  ConsumerState<IncomingCallHost> createState() => _IncomingCallHostState();
}

class _IncomingCallHostState extends ConsumerState<IncomingCallHost> {
  AudioPlayer? _player;
  late final ProviderSubscription<EnsureCallRingPushRuleUseCase> _pushRules;
  late final AppLifecycleListener _lifecycle;
  late final ChildBackButtonDispatcher _callBack = widget.backButtonDispatcher
      .createChildBackButtonDispatcher();
  late final _callRoutes = _CallRoutesObserver(_onCallRoutesChanged);
  var _hasCalls = false;

  @override
  void initState() {
    super.initState();
    _callBack.addCallback(_onCallBack);
    // Twake Space Chat D106: once per account, so that its push rings. The
    // use case is rebuilt for each account.
    _pushRules = ref.listenManual(
      ensureCallRingPushRuleUseCaseProvider,
      (_, ensure) => unawaited(ensure.execute()),
      fireImmediately: true,
    );
    if (PlatformInfos.isAndroid) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_askForFullScreen()),
      );
    }
    _lifecycle = AppLifecycleListener(onResume: _onResume);
  }

  /// The update gate covers the app: nothing rings over it. A call already on
  /// screen stays there until it ends, so that the user can hang up.
  bool get _isUpdateForced => ref.read(forcedStoreUpdateProvider).value != null;

  /// The band of a minimized call shows above the gate: opened again from
  /// there, the call must be on screen to be hung up.
  bool get _isBackFromBand =>
      ref.read(callControllerProvider) is CallConnected &&
      ref.read(miniCallControllerProvider) is! MiniCallShown;

  void _onResume() {
    _onState(ref.read(incomingCallControllerProvider));
    // A call may ring from a push while the app is in the background.
    if (PlatformInfos.isAndroid) unawaited(_askForFullScreen());
  }

  /// On screen the app rings it: the push notification of that ring stops.
  /// Off screen that notification is the ring, over the lock screen too.
  void _stopPushRing(IncomingCallState state) {
    if (state is! IncomingCallRinging) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (CallRingNotification.isOffScreen(lifecycle)) return;
    unawaited(CallRingNotification.cancel(state.ring.eventId));
  }

  /// Android 14 shows the calls of an app the user has not allowed as a
  /// notification only: asked once, after a call rang from a push.
  Future<void> _askForFullScreen() async {
    final context = widget.navigatorKey.currentContext;
    if (context == null) return;
    final shouldAsk = await CallRingNotification.shouldAskForFullScreen(
      await SharedPreferences.getInstance(),
      canUseFullScreen: AndroidCallScreen.canUseFullScreenIntent,
      // The dialog would cover the ring, and Allow would leave it.
      isRinging: () =>
          mounted &&
          ref.read(incomingCallControllerProvider) is IncomingCallRinging,
    );
    if (!shouldAsk || !mounted || !context.mounted) return;
    final l10n = L10n.of(context)!;
    final answer = await showConfirmAlertDialog(
      context: context,
      title: l10n.callFullScreenTitle,
      message: l10n.callFullScreenBody,
      okLabel: l10n.allow,
      cancelLabel: l10n.notNow,
    );
    if (answer != ConfirmResult.ok) return;
    await FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestFullScreenIntentPermission();
  }

  void _onCallRoutesChanged() {
    // Read now: a call answered before the gate applies stays on screen, even
    // when the check ends before the next frame.
    final wasForced = _isUpdateForced && !_isBackFromBand;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final isOpen = widget.callNavigatorKey.currentState?.canPop() ?? false;
      final hasCalls = isOpen && (_hasCalls || !wasForced);
      if (hasCalls) {
        _callBack.takePriority();
      } else {
        widget.backButtonDispatcher.forget(_callBack);
      }
      if (hasCalls != _hasCalls) setState(() => _hasCalls = hasCalls);
    });
  }

  /// Back stays on the call: the app under it is out of sight.
  Future<bool> _onCallBack() async {
    await widget.callNavigatorKey.currentState?.maybePop();
    return true;
  }

  @override
  void dispose() {
    _callBack.removeCallback(_onCallBack);
    _pushRules.close();
    _lifecycle.dispose();
    _stopRing();
    super.dispose();
  }

  void _onState(IncomingCallState state) {
    _stopPushRing(state);
    final rings = state is IncomingCallRinging && !state.isInCall;
    if (!rings || _isUpdateForced) {
      _stopRing();
      return;
    }
    // Off screen its push notification rings it; the app rings on resume.
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (!CallRingNotification.isOffScreen(lifecycle)) unawaited(_startRing());
  }

  Future<void> _startRing() async {
    if (_player != null) return;
    // Not the shared session attributes: a later configure would replace
    // the ringtone ones.
    final player = _player = widget.createPlayer(
      androidApplyAudioAttributes: false,
    );
    try {
      await player.setAndroidAudioAttributes(IncomingCallHost.ringAttributes);
      await player.setLoopMode(LoopMode.one);
      await player.setAudioSource(
        AudioSource.asset(IncomingCallHost.ringAsset),
      );
      if (identical(_player, player)) await player.play();
    } on Exception {
      // A ring without sound still shows.
    }
  }

  void _stopRing() {
    final player = _player;
    _player = null;
    unawaited(player?.dispose());
  }

  void _answer() {
    // The banner may still be there for a frame after the gate applies.
    if (_isUpdateForced) return;
    final ring = ref.read(incomingCallControllerProvider.notifier).answer();
    final context = widget.callNavigatorKey.currentContext;
    if (ring == null || context == null) return;
    unawaited(
      CallScreen.open(
        context,
        roomId: ring.room.id,
        title: ring.roomName ?? ring.room.id,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(incomingCallControllerProvider, (_, next) => _onState(next));
    ref.listen(forcedStoreUpdateProvider, (_, _) {
      _onState(ref.read(incomingCallControllerProvider));
      _onCallRoutesChanged();
    });
    final state = ref.watch(incomingCallControllerProvider);
    final forced = ref.watch(forcedStoreUpdateProvider).value != null;
    return Stack(
      children: [
        widget.child,
        Offstage(
          offstage: !_hasCalls,
          child: ExcludeFocus(
            excluding: !_hasCalls,
            child: HeroControllerScope.none(
              child: Navigator(
                key: widget.callNavigatorKey,
                observers: [_callRoutes, ...widget.callObservers],
                onGenerateRoute: (_) => PageRouteBuilder<void>(
                  opaque: false,
                  pageBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
        if (state case IncomingCallRinging(:final ring) when !forced)
          Positioned(
            left: 8,
            right: 8,
            top: 0,
            child: SafeArea(
              child: IncomingCallBanner(
                ring: ring,
                onAnswer: _answer,
                onDecline: () => unawaited(
                  ref.read(incomingCallControllerProvider.notifier).decline(),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _CallRoutesObserver extends NavigatorObserver {
  _CallRoutesObserver(this.onChanged);

  final VoidCallback onChanged;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      onChanged();
}
