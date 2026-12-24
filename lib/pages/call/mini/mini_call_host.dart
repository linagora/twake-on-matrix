import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/call/call_error_text.dart';
import 'package:twake_chat/pages/call/call_screen.dart';
import 'package:twake_chat/pages/call/mini/mini_call_controller.dart';
import 'package:twake_chat/pages/call/mini/mini_call_state.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

/// Puts the band of a minimized call above the app, which it pushes down.
class MiniCallHost extends ConsumerWidget {
  const MiniCallHost({
    required this.navigatorKey,
    required this.appNavigatorKey,
    required this.child,
    super.key,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final GlobalKey<NavigatorState> appNavigatorKey;
  final Widget child;

  void _expand(String roomId, String title) {
    final context = navigatorKey.currentContext;
    if (context == null) return;
    unawaited(CallScreen.open(context, roomId: roomId, title: title));
  }

  // The app lock covers the app with a route of its own, which hides the toast.
  Future<void> _untilTheAppShows() {
    final context = appNavigatorKey.currentContext;
    final route = context == null ? null : ModalRoute.of(context);
    final covering = route?.secondaryAnimation;
    if (route == null || route.isCurrent || covering == null) {
      return Future.value();
    }
    final shown = Completer<void>();
    void onStatus(AnimationStatus status) {
      if (!status.isDismissed) return;
      covering.removeStatusListener(onStatus);
      shown.complete();
    }

    covering.addStatusListener(onStatus);
    return shown.future;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(miniCallControllerProvider, (_, mini) {
      if (mini case MiniCallFailed(:final error)) {
        unawaited(
          _untilTheAppShows().then((_) {
            if (!context.mounted) return;
            TwakeSnackBar.show(
              context,
              error.describe(L10n.of(context)!),
              kind: TwakeToastKind.error,
            );
          }),
        );
      }
    });
    final mini = ref.watch(miniCallControllerProvider);
    final band = switch (mini) {
      MiniCallShown(:final roomId, :final title, :final peopleCount) =>
        MiniCallBand(
          title: title,
          peopleCount: peopleCount,
          onExpand: () => _expand(roomId, title),
          onHangUp: () =>
              unawaited(ref.read(miniCallControllerProvider.notifier).hangUp()),
        ),
      MiniCallHidden() || MiniCallFailed() => null,
    };
    final media = MediaQuery.of(context);
    // The same children whether the band shows or not: the app keeps its state.
    return Column(
      children: [
        band ?? const SizedBox.shrink(),
        Expanded(
          child: MediaQuery(
            data: band == null ? media : media.removePadding(removeTop: true),
            child: child,
          ),
        ),
      ],
    );
  }
}

/// The call that goes on: a press brings it back, as the band of Twake Space
/// Chat on a phone (its D571).
class MiniCallBand extends StatelessWidget {
  const MiniCallBand({
    required this.title,
    required this.peopleCount,
    required this.onExpand,
    required this.onHangUp,
    super.key,
  });

  final String title;
  final int peopleCount;
  final VoidCallback onExpand;
  final VoidCallback onHangUp;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        child: SafeArea(
          bottom: false,
          // Above the navigator: no route gives it a Material nor an Overlay.
          child: Overlay.wrap(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Semantics(
                button: true,
                label: l10n.callBackTo,
                onTap: onExpand,
                child: InkWell(
                  key: const Key('mini-call'),
                  onTap: onExpand,
                  child: LinagoraAlert(
                    color: LinagoraAlertColor.success,
                    icon: Icons.call,
                    title: title,
                    titleMaxLines: 1,
                    message: l10n.callPeopleIn(peopleCount),
                    messageMaxLines: 1,
                    liveRegion: false,
                    action: LinagoraAlertAction(
                      label: l10n.callHangUp,
                      icon: Icons.call_end,
                      onPressed: onHangUp,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
