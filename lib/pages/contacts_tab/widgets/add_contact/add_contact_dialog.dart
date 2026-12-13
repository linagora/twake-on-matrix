import 'dart:async';

import 'package:collection/collection.dart';
import 'package:dartz/dartz.dart' hide State;
import 'package:debounce_throttle/debounce_throttle.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/data/model/addressbook/address_book.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/app_state/contact/post_address_book_state.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_controller.dart';
import 'package:twake_chat/pages/contacts_tab/providers/contacts_providers.dart';
import 'package:twake_chat/presentation/extensions/contact/unified_contact_extension.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/model/extensions/contact/address_book_extension.dart';
import 'package:twake_chat/domain/usecase/contacts/post_address_book_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_navigator.dart';
import 'package:twake_chat/pages/contacts_tab/widgets/add_contact/add_contact_dialog_view.dart';
import 'package:twake_chat/pages/contacts_tab/widgets/add_contact/add_contact_dialog_view_web.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact_constant.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/twake_cupertino_page.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';
import 'package:twake_chat/domain/direct_chat/usecases/find_direct_chat_usecase.provider.dart';
import 'package:matrix/matrix.dart';

Future<void> showAddContactDialog(
  BuildContext context, {
  String? displayName,
  String? matrixId,
}) {
  if (PlatformInfos.isMobile) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: LinagoraSysColors.material().onPrimary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      useSafeArea: true,
      scrollControlDisabledMaxHeightRatio: 0.8,
      builder: (context) {
        return AddContactDialog(displayName: displayName, matrixId: matrixId);
      },
    );
  }

  return showDialog(
    context: context,
    builder: (context) {
      return Dialog(
        backgroundColor: LinagoraSysColors.material().onPrimary,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
        insetPadding: const EdgeInsets.all(16),
        child: AddContactDialog(displayName: displayName, matrixId: matrixId),
      );
    },
  );
}

class AddContactDialog extends ConsumerStatefulWidget {
  const AddContactDialog({super.key, this.displayName, this.matrixId});

  final String? displayName;
  final String? matrixId;

  @override
  ConsumerState<AddContactDialog> createState() => AddContactDialogController();
}

class AddContactDialogController extends ConsumerState<AddContactDialog> {
  String firstName = '';
  String lastName = '';
  final matrixIdHintText = '@example:twake.app';
  late final ValueNotifier<String> userName;
  final usernameErrorMessage = ValueNotifier<String?>(null);
  late final validateUsernameDebouncer = Debouncer<String?>(
    const Duration(milliseconds: 1200),
    initialValue: null,
    onChanged: (value) {
      if (value?.isValidMatrixId == true || value?.isEmpty == true) {
        usernameErrorMessage.value = null;
      } else {
        usernameErrorMessage.value = L10n.of(context)!.invalidUsername;
      }
    },
  );

  List<PresentationContact> get availableContacts {
    try {
      return ProviderScope.containerOf(context, listen: false)
              .read(contactsControllerProvider)
              .asData
              ?.value
              .where((contact) => contact.isAddressBookContact)
              .map((contact) => contact.toPresentationContact())
              .toList() ??
          [];
    } catch (_) {
      return [];
    }
  }

  void onUsernameChanged(String value) {
    userName.value = value;
    usernameErrorMessage.value = null;
    validateUsernameDebouncer.value = value;
  }

  Future<void> onSave() async {
    if (!userName.value.isValidMatrixId) return;

    final existedContact = availableContacts.firstWhereOrNull(
      (contact) => contact.matrixId == userName.value,
    );

    if (existedContact == null) {
      final result =
          await TwakeDialog.showFutureLoadingDialogFullScreen<
            Either<Failure, Success>
          >(
            future: () => getIt
                .get<PostAddressBookInteractor>()
                .execute(
                  addressBooks: [
                    AddressBook(
                      mxid: userName.value,
                      displayName: '$firstName $lastName',
                    ),
                  ],
                )
                .last,
          );
      final state = result.result?.fold(
        (failure) => failure,
        (success) => success,
      );
      if (state is PostAddressBookFailureState) {
        TwakeSnackBar.show(context, state.exception.toString());
        return;
      } else if (state is PostAddressBookSuccessState) {
        final container = ProviderScope.containerOf(context, listen: false);
        unawaited(
          container.read(contactsControllerProvider.notifier).refresh(),
        );
        // The address book changed: the other devices must refresh too.
        unawaited(
          container.read(addressBookBroadcasterProvider).notifyOtherDevices(),
        );
        final createdContact = state.updatedAddressBooks.firstOrNull
            ?.toPresentationContact()
            .firstOrNull;
        if (PlatformInfos.isMobile) {
          Navigator.pop(context);
          Navigator.of(context).push(
            TwakeCupertinoPageRoute(
              builder: (context) => ChatProfileInfoNavigator(
                isInStack: true,
                onBack: context.pop,
                contact: createdContact,
              ),
            ),
          );
        } else {
          chatWithUser(userName.value, contact: createdContact);
        }
      }
      return;
    }

    chatWithUser(userName.value, contact: existedContact);
  }

  void chatWithUser(String matrixId, {PresentationContact? contact}) async {
    final found = await TwakeDialog.showFutureLoadingDialogFullScreen(
      future: () => ref
          .read(findDirectChatUseCaseProvider)
          .execute(contactMxId: matrixId),
    );
    if (!mounted || found.error != null) return;
    final existedRoomId = found.result;

    Navigator.pop(context);

    if (existedRoomId != null) {
      return RoomRoute(roomid: existedRoomId).go(context);
    }

    Router.neglect(
      context,
      () => context.go(
        '/rooms/draftChat',
        extra: {
          PresentationContactConstant.receiverId: contact?.matrixId ?? '',
          PresentationContactConstant.displayName: contact?.displayName ?? '',
          PresentationContactConstant.status: '',
        },
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    firstName = widget.displayName ?? '';

    userName = ValueNotifier(widget.matrixId ?? '');
  }

  @override
  void dispose() {
    userName.dispose();
    usernameErrorMessage.dispose();
    validateUsernameDebouncer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PlatformInfos.isMobile
        ? AddContactDialogView(controller: this)
        : AddContactDialogViewWeb(controller: this);
  }
}
