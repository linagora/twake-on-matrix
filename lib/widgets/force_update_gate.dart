import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/data/app_update/forced_store_update.provider.dart';
import 'package:twake_chat/domain/app_update/entities/store_update.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

/// Replaces [child] by a blocking "update required" screen while the store
/// has a newer (major, minor) version. Checked at start and on resume.
class ForceUpdateGate extends ConsumerStatefulWidget {
  const ForceUpdateGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ForceUpdateGate> createState() => _ForceUpdateGateState();
}

class _ForceUpdateGateState extends ConsumerState<ForceUpdateGate>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(forcedStoreUpdateProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final update = ref.watch(forcedStoreUpdateProvider).value;
    if (update == null) return widget.child;
    return Overlay.wrap(child: _updateScreen(context, update));
  }

  Widget _updateScreen(BuildContext context, StoreUpdate update) {
    final l10n = L10n.of(context)!;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(LinagoraSpacing.base * 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LinagoraEmptyState(
                  compact: true,
                  illustration: Icon(
                    Icons.system_update,
                    size: LinagoraEmptyState.compactIllustrationSize / 2,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: l10n.forceUpdateTitle,
                ),
                const SizedBox(height: LinagoraSpacing.base * 2),
                Text(
                  l10n.forceUpdateMessage(update.version),
                  style: LinagoraTextStyle.material().bodyLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: LinagoraSpacing.base * 2),
                LinagoraButton(
                  onPressed: update.openStore,
                  label: l10n.forceUpdateButton,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
