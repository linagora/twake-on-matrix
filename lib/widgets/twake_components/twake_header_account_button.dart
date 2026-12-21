import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/contacts_tab/providers/matrix_profile_providers.dart';
import 'package:twake_chat/presentation/extensions/contact/matrix_user_profile_extension.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/widgets/mixins/on_account_data_listen_mixin.dart';
import 'package:twake_chat/widgets/twake_components/twake_header_account_avatar.dart';
import 'package:twake_chat/widgets/twake_components/twake_header_style.dart';

/// The avatar of the active account at the start of a tab's header.
class TwakeHeaderAccountButton extends ConsumerStatefulWidget {
  const TwakeHeaderAccountButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  ConsumerState<TwakeHeaderAccountButton> createState() =>
      _TwakeHeaderAccountButtonState();
}

class _TwakeHeaderAccountButtonState
    extends ConsumerState<TwakeHeaderAccountButton>
    with OnProfileChangeMixin {
  final ValueNotifier<Profile?> _announced = ValueNotifier(null);

  void _listenProfileChanges(Client? client) {
    onAccountDataSubscription?.cancel();
    onAccountDataSubscription = null;
    _announced.value = null;
    // Null once the last account logged out.
    if (client == null) return;
    listenOnProfileChangeStream(
      client: client,
      onProfileChanged: (newProfile) {
        _announced.value = newProfile;
        ref.invalidate(matrixUserProfileProvider(newProfile.userId));
      },
    );
  }

  void _refetchProfile() {
    if (!mounted) return;
    final userId = ref.read(activeUserIdProvider);
    if (userId != null) ref.invalidate(matrixUserProfileProvider(userId));
  }

  @override
  void initState() {
    super.initState();
    _listenProfileChanges(ref.read(activeMatrixClientProvider));
    WidgetsBinding.instance.addPostFrameCallback((_) => _refetchProfile());
  }

  @override
  void dispose() {
    onAccountDataSubscription?.cancel();
    _announced.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(activeMatrixClientProvider, (previous, next) {
      if (next != previous) _listenProfileChanges(next);
    });
    final userId = ref.watch(activeUserIdProvider) ?? '';
    final fetched = userId.isEmpty
        ? null
        : ref.watch(matrixUserProfileProvider(userId)).value;
    return Padding(
      padding: TwakeHeaderStyle.accountAvatarPadding,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: ValueListenableBuilder(
          valueListenable: _announced,
          builder: (context, announced, _) {
            final profile = announced?.userId == userId
                ? announced!
                : fetched.toProfile(userId);
            return TwakeHeaderAccountAvatar(
              userId: profile.userId,
              name: profile.displayName ?? profile.userId.localpart,
              avatarUrl: profile.avatarUrl,
              onTap: widget.onTap,
            );
          },
        ),
      ),
    );
  }
}
