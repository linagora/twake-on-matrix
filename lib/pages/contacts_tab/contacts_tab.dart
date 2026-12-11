import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/direct_chat/usecases/find_direct_chat_usecase.provider.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/domain/model/extensions/homeserver_summary_extensions.dart';
import 'package:twake_chat/presentation/mixins/comparable_presentation_contact_mixin.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_tab_view.dart';
import 'package:twake_chat/presentation/mixins/contacts_view_controller_mixin.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact_constant.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/string_extension.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:go_router/go_router.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:matrix/matrix.dart';

class ContactsTab extends ConsumerStatefulWidget {
  final Widget? bottomNavigationBar;
  final VoidCallback? onOpenSettings;

  const ContactsTab({super.key, this.bottomNavigationBar, this.onOpenSettings});

  @override
  ConsumerState<ContactsTab> createState() => ContactsTabController();
}

class ContactsTabController extends ConsumerState<ContactsTab>
    with
        ComparablePresentationContactMixin,
        ContactsViewControllerMixin,
        WidgetsBindingObserver,
        AutomaticKeepAliveClientMixin {
  final responsive = getIt.get<ResponsiveUtils>();

  Client get client => ref.read(matrixClientProvider);

  /// The Contacts page reflects the ToM Address Book only; DMs found by the
  /// SDK must not be listed here (issue #3097).
  @override
  bool get enableRecentContacts => false;

  ProviderSubscription<bool>? _invitationEnabledSubscription;

  @override
  bool get isInvitationEnabled =>
      mounted && ref.read(loginHomeserverSummaryProvider).isInvitationEnabled;

  @override
  void initState() {
    super.initState();
    seedContactsFromStore(context);
    // The well-known can land after contacts without a Matrix ID were hidden.
    _invitationEnabledSubscription = ref.listenManual(
      loginHomeserverSummaryProvider.select(
        (summary) => summary.isInvitationEnabled,
      ),
      (_, _) => refreshAllContacts(
        context: context,
        client: client,
        matrixLocalizations: MatrixLocals(L10n.of(context)!),
      ),
    );
    SchedulerBinding.instance.addPostFrameCallback((_) async {
      WidgetsBinding.instance.addObserver(this);
      if (mounted) {
        synchronizeContactsOnContactTab(
          context: context,
          client: client,
          matrixLocalizations: MatrixLocals(L10n.of(context)!),
        );
      }
    });

    _listenFocusTextEditing();
  }

  void _listenFocusTextEditing() {
    searchFocusNode.addListener(() {
      isSearchModeNotifier.value = searchFocusNode.hasFocus;
    });
  }

  Future<void> onContactTap({
    required BuildContext context,
    required String path,
    required PresentationContact contact,
  }) async {
    final matrixId = contact.matrixId;
    if (matrixId == null || matrixId.isEmpty) {
      Logs().e('ContactsTabController::onContactTap: no MatrixId');
      return;
    }

    if (matrixId.isCurrentMatrixId(context)) {
      goToSettingsProfile();
      return;
    }
    final found = await TwakeDialog.showFutureLoadingDialogFullScreen(
      future: () => ref
          .read(findDirectChatUseCaseProvider)
          .execute(contactMxId: matrixId),
    );
    if (!context.mounted || found.error != null) return;
    final roomId = found.result;
    if (roomId == null) {
      goToDraftChat(context: context, path: path, contact: contact);
    } else {
      context.go('/$path/$roomId');
    }
  }

  void goToSettingsProfile() {
    const ProfileRoute().go(context);
  }

  void goToDraftChat({
    required BuildContext context,
    required String path,
    required PresentationContact contact,
  }) {
    if (contact.matrixId != client.userID) {
      Router.neglect(
        context,
        () => context.go(
          '/$path/draftChat',
          extra: {
            PresentationContactConstant.receiverId: contact.matrixId ?? '',
            PresentationContactConstant.displayName: contact.displayName ?? '',
            PresentationContactConstant.status: '',
          },
        ),
      );
    }
  }

  Future<void> retrySynchronizeContacts() async {
    if (!mounted) {
      return;
    }

    await retrySynchronizeContactsOnContactTab(
      context: context,
      client: client,
      matrixLocalizations: MatrixLocals(L10n.of(context)!),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    final client = ref.read(activeMatrixClientProvider);
    if (client == null) return;
    await handleDidChangeAppLifecycleState(
      state,
      context: context,
      client: client,
    );
  }

  @override
  void dispose() {
    _invitationEnabledSubscription?.close();
    disposeContactsMixin();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ContactsTabView(
      contactsController: this,
      bottomNavigationBar: widget.bottomNavigationBar,
      onOpenSettings: widget.onOpenSettings,
    );
  }
}
