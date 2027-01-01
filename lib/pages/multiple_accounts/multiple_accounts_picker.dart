import 'package:collection/collection.dart';
import 'package:twake_chat/domain/profile/entities/account_profile.dart';
import 'package:twake_chat/pages/twake_welcome/twake_welcome.dart';
import 'package:twake_chat/presentation/extensions/multiple_accounts/account_profile_extension.dart';
import 'package:twake_chat/presentation/multiple_account/twake_chat_presentation_account.dart';
import 'package:twake_chat/utils/client_manager.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/layouts/agruments/switch_active_account_body_args.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/set_active_client_state.dart';
import 'package:twake_chat/widgets/twake_components/twake_header_style.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:linagora_design_flutter/multiple_account/models/twake_presentation_account.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

typedef OnGoToAccountSettings = void Function(TwakePresentationAccount account);

class MultipleAccountsPickerController {
  final BuildContext context;
  final List<AccountProfile> accounts;

  MultipleAccountsPickerController({
    required this.context,
    required this.accounts,
  });

  MatrixState get _matrixState => Matrix.of(context);

  /// The [accounts] that hold a session, each with the client to switch to.
  List<TwakeChatPresentationAccount> _presentationAccounts() {
    final clients = ClientManager.loggedIn(_matrixState.accountClients);
    final activeUserId = _matrixState.client.userID;
    return [
      for (final account in accounts)
        if (clients.firstWhereOrNull((c) => c.userID == account.userId)
            case final client?)
          account.toTwakeChatPresentationAccount(
            client: client,
            activeUserId: activeUserId,
          ),
    ];
  }

  void showMultipleAccountsPicker({
    required VoidCallback onGoToAccountSettings,
  }) async {
    final multipleAccounts = _presentationAccounts();
    multipleAccounts.sort((pre, next) {
      return pre.accountActiveStatus.index.compareTo(
        next.accountActiveStatus.index,
      );
    });
    MultipleAccountPicker.showMultipleAccountPicker(
      accounts: multipleAccounts,
      context: context,
      onAddAnotherAccount: _onAddAnotherAccount,
      onGoToAccountSettings: onGoToAccountSettings,
      onSetAccountAsActive: (account) async => await _onSetAccountAsActive(
        multipleAccounts: multipleAccounts,
        account: account,
      ),
      titleAddAnotherAccount: L10n.of(context)!.addAnotherAccount,
      titleAccountSettings: L10n.of(context)!.accountSettings,
      logoApp: Padding(
        padding: TwakeHeaderStyle.logoAppOfMultiplePadding,
        child: Text(
          L10n.of(context)!.selectAccount,
          style: TwakeHeaderStyle.selectAccountTextStyle(context),
        ),
      ),
      accountNameStyle: Theme.of(context).textTheme.bodyLarge!.copyWith(
        color: Theme.of(context).colorScheme.onSurface,
      ),
      accountIdStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      addAnotherAccountStyle: Theme.of(context).textTheme.labelLarge!.copyWith(
        color: Theme.of(context).colorScheme.onPrimary,
      ),
      titleAccountSettingsStyle: Theme.of(context).textTheme.labelLarge!
          .copyWith(color: Theme.of(context).colorScheme.primary),
    );
  }

  Future<void> _onSetAccountAsActive({
    required List<TwakeChatPresentationAccount> multipleAccounts,
    required TwakePresentationAccount account,
  }) async {
    final client = multipleAccounts
        .firstWhereOrNull((element) => element.accountId == account.accountId)
        ?.clientAccount;
    if (client == null || _matrixState.isSettledOn(client)) return;
    await _setActiveClient(client);
  }

  void _onAddAnotherAccount() {
    const AddAccountRoute(
      $extra: TwakeWelcomeArg(twakeIdType: TwakeWelcomeType.otherAccounts),
    ).push(context);
  }

  Future<void> _setActiveClient(Client newClient) async {
    var switched = false;
    try {
      TwakeDialog.showLoadingDialog(context);
      final result = await _matrixState.setActiveClient(newClient);
      switched = result.isSuccess;
      if (switched) {
        await _matrixState.cancelContactsLookup();
        if (!context.mounted) return;
        context.go(
          '/rooms',
          extra: SwitchActiveAccountBodyArgs(newActiveClient: newClient),
        );
      } else if (result != SetActiveClientState.superseded) {
        // A superseded request is answered by the newer one.
        _showNotSwitched();
      }
    } catch (e) {
      Logs().e('MultipleAccountsPickerController::_setActiveClient', e);
      if (!switched) _showNotSwitched();
    } finally {
      if (context.mounted) TwakeDialog.hideLoadingDialog(context);
    }
  }

  void _showNotSwitched() {
    if (!context.mounted) return;
    TwakeSnackBar.show(context, L10n.of(context)!.oopsSomethingWentWrong);
  }
}
