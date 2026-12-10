import 'dart:async';

import 'package:twake_chat/domain/model/extensions/homeserver_summary_extensions.dart';
import 'package:twake_chat/presentation/mixins/contacts_view_controller_mixin.dart';
import 'package:twake_chat/presentation/mixins/go_to_group_chat_mixin.dart';
import 'package:twake_chat/presentation/mixins/invite_external_contact_mixin.dart';
import 'package:twake_chat/pages/new_private_chat/new_private_chat_controller.dart';
import 'package:twake_chat/pages/new_private_chat/new_private_chat_state.dart';
import 'package:twake_chat/pages/new_private_chat/new_private_chat_view.dart';
import 'package:twake_chat/presentation/mixins/go_to_direct_chat_mixin.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/presentation/model/search/presentation_search.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/utils/localized_exception_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

class NewPrivateChat extends ConsumerStatefulWidget {
  const NewPrivateChat({super.key});

  @override
  NewPrivateChatScreenState createState() => NewPrivateChatScreenState();
}

class NewPrivateChatScreenState extends ConsumerState<NewPrivateChat>
    with
        ContactsViewControllerMixin,
        GoToDraftChatMixin,
        WidgetsBindingObserver,
        InviteExternalContactMixin,
        GoToGroupChatMixin {
  final scrollController = ScrollController();

  ProviderSubscription<bool>? _invitationEnabledSubscription;

  @override
  bool get enableRecentContacts => false;

  @override
  bool get isInvitationEnabled =>
      mounted && ref.read(loginHomeserverSummaryProvider).isInvitationEnabled;

  @override
  void initState() {
    super.initState();
    // The well-known can land after contacts without a Matrix ID were hidden.
    _invitationEnabledSubscription = ref.listenManual(
      loginHomeserverSummaryProvider.select(
        (summary) => summary.isInvitationEnabled,
      ),
      (_, _) => refreshAllContacts(
        context: context,
        client: ref.read(matrixClientProvider),
        matrixLocalizations: MatrixLocals(L10n.of(context)!),
      ),
    );
    SchedulerBinding.instance.addPostFrameCallback((_) async {
      WidgetsBinding.instance.addObserver(this);
      if (mounted) {
        final client = ref.read(matrixClientProvider);
        initialFetchContacts(
          context: context,
          client: client,
          matrixLocalizations: MatrixLocals(L10n.of(context)!),
        );
      }
    });
    // FIXME: Find out solution for disable load more in search
    // searchContactsController.onSearchKeywordChanged = (searchKey) {
    //   disableLoadMoreInSearch();
    // };
  }

  void onContactAction(BuildContext context, PresentationContact contact) {
    final matrixId = contact.matrixId;
    if (matrixId == null || matrixId.isEmpty) return;
    unawaited(
      ref
          .read(newPrivateChatControllerProvider.notifier)
          .openContact(matrixId: matrixId, displayName: contact.displayName),
    );
  }

  void openSavedMessages() {
    if (!mounted) return;
    unawaited(
      ref
          .read(newPrivateChatControllerProvider.notifier)
          .openSavedMessages(name: L10n.of(context)!.savedMessagesRoom),
    );
  }

  void _onStateChanged(
    NewPrivateChatState? previous,
    NewPrivateChatState next,
  ) {
    if (previous is NewPrivateChatOpeningSavedMessages) {
      TwakeDialog.hideLoadingDialog(context);
    }
    switch (next) {
      case NewPrivateChatOpeningSavedMessages():
        TwakeDialog.showLoadingDialog(context);
      case NewPrivateChatSavedMessagesFailed():
        TwakeSnackBar.showError(
          context,
          L10n.of(context)!.savedMessagesRoomFailed,
          onRetry: openSavedMessages,
        );
      case NewPrivateChatRoom(:final roomId):
        RoomRoute(roomid: roomId).push(context);
      case NewPrivateChatDraft(:final matrixId, :final displayName):
        goToDraftChat(
          context: context,
          path: 'rooms',
          contactPresentationSearch: ContactPresentationSearch(
            matrixId: matrixId,
            displayName: displayName,
          ),
        );
      case NewPrivateChatFailed(:final error):
        TwakeSnackBar.show(context, error.toLocalizedString(context));
      case NewPrivateChatIdle() || NewPrivateChatOpening():
        break;
    }
  }

  void onExternalContactAction(
    BuildContext context,
    PresentationContact contact,
  ) {
    showInviteExternalContactDialog(context, () {
      onContactAction(context, contact);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    await handleDidChangeAppLifecycleState(
      state,
      context: context,
      client: ref.read(matrixClientProvider),
    );
  }

  @override
  void dispose() {
    _invitationEnabledSubscription?.close();
    WidgetsBinding.instance.removeObserver(this);
    disposeContactsMixin();
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(newPrivateChatControllerProvider, _onStateChanged);
    return NewPrivateChatView(this);
  }
}
