import 'dart:async';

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
  final ValueNotifier<Profile> _profile = ValueNotifier(Profile(userId: ''));

  Future<void> _loadProfile() async {
    _profile.value = Profile(userId: '');
    final userId = ref.read(activeUserIdProvider);
    if (userId == null) return;
    final data = await ref.read(matrixUserProfileProvider(userId).future);
    if (!mounted || ref.read(activeUserIdProvider) != userId) return;
    _profile.value = data.toProfile(userId);
  }

  void _listenProfileChanges(Client? client) {
    onAccountDataSubscription?.cancel();
    onAccountDataSubscription = null;
    // Null once the last account logged out.
    if (client == null) return;
    listenOnProfileChangeStream(
      client: client,
      currentProfile: _profile.value,
      onProfileChanged: (newProfile) => _profile.value = newProfile,
    );
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadProfile());
    _listenProfileChanges(ref.read(activeMatrixClientProvider));
  }

  @override
  void dispose() {
    onAccountDataSubscription?.cancel();
    _profile.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(activeMatrixClientProvider, (previous, next) {
      if (next == previous) return;
      unawaited(_loadProfile());
      _listenProfileChanges(next);
    });
    ref.listen(activeUserIdProvider, (previous, next) {
      if (next != null && next != previous) unawaited(_loadProfile());
    });
    return Padding(
      padding: TwakeHeaderStyle.accountAvatarPadding,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: ValueListenableBuilder(
          valueListenable: _profile,
          builder: (context, profile, _) => TwakeHeaderAccountAvatar(
            userId: profile.userId,
            name: profile.displayName ?? profile.userId.localpart,
            avatarUrl: profile.avatarUrl,
            onTap: widget.onTap,
          ),
        ),
      ),
    );
  }
}
