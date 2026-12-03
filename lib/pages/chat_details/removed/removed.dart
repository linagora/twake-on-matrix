import 'dart:async';

import 'package:dartz/dartz.dart' hide State;
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/utils/user_extension.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/room_members/exceptions/room_members_exception.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit_view_style.dart';
import 'package:twake_chat/pages/chat_details/removed/removed_search_state.dart';
import 'package:twake_chat/pages/chat_details/room_members_controller.dart';
import 'package:twake_chat/pages/chat_details/room_members_state.dart';
import 'package:twake_chat/pages/chat_details/removed/removed_view.dart';
import 'package:twake_chat/pages/search/search_debouncer_mixin.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class Removed extends ConsumerStatefulWidget {
  final Room room;

  const Removed({super.key, required this.room});

  @override
  RemovedController createState() => RemovedController();
}

class RemovedController extends ConsumerState<Removed>
    with SearchDebouncerMixin {
  final responsive = getIt.get<ResponsiveUtils>();

  ProviderSubscription<RoomMembersState>? _roomMembersSubscription;

  final textEditingController = TextEditingController();

  final inputFocus = FocusNode();

  final ValueNotifier<Either<Failure, Success>> searchUserResults =
      ValueNotifier<Either<Failure, Success>>(
        Right(RemovedSearchInitialState()),
      );

  void onBack() {
    Navigator.of(context).pop();
  }

  List<User> get removedMember => widget.room.getBannedMembers();

  void initialRemoved() {
    searchUserResults.value = Right(
      RemovedSearchSuccessState(removedMember: removedMember, keyword: ''),
    );
  }

  void handleSearchResults(String searchTerm) {
    if (searchTerm.isEmpty) {
      searchUserResults.value = Right(
        RemovedSearchSuccessState(removedMember: removedMember, keyword: ''),
      );
      return;
    }

    final searchResults = removedMember.searchUsers(searchTerm);

    Logs().d(
      "RemovedController::handleSearchResults: $searchTerm, results: ${searchResults.length}",
    );

    if (searchResults.isEmpty) {
      searchUserResults.value = Left(
        RemovedSearchEmptyState(keyword: searchTerm),
      );
      return;
    }

    searchUserResults.value = Right(
      RemovedSearchSuccessState(
        removedMember: searchResults,
        keyword: searchTerm,
      ),
    );
  }

  void handleOnTapUnbanUser(User user) {
    unawaited(
      ref
          .read(roomMembersControllerProvider(widget.room.id).notifier)
          .unban(user.id),
    );
  }

  void _onRoomMembersStateChanged(
    RoomMembersState? previous,
    RoomMembersState next,
  ) {
    switch (next) {
      case RoomMembersBusy(action: RoomMembersAction.unban):
        TwakeDialog.showLoadingDialog(context);
      case RoomMembersDone(action: RoomMembersAction.unban):
        refreshRemoved();
      case RoomMembersFailed(action: RoomMembersAction.unban, :final error):
        TwakeDialog.hideLoadingDialog(context);
        final l10n = L10n.of(context)!;
        TwakeSnackBar.show(context, switch (error) {
          RoomMembersFailedException() ||
          RoomMembersNotBannedException() => l10n.oopsSomethingWentWrong,
          RoomMembersPermissionDeniedException() =>
            l10n.permissionErrorUnbanUser,
        });
      case RoomMembersIdle()
          when previous == const RoomMembersState.busy(RoomMembersAction.unban):
        TwakeDialog.hideLoadingDialog(context);
      default:
        break;
    }
  }

  void refreshRemoved() {
    Future.delayed(const Duration(milliseconds: 300)).then((_) {
      TwakeDialog.hideLoadingDialog(context);

      if (removedMember.isEmpty) {
        Navigator.pop(context);
        return;
      }
      initialRemoved();
    });
  }

  @override
  void initState() {
    initialRemoved();
    _roomMembersSubscription = ref.listenManual(
      roomMembersControllerProvider(widget.room.id),
      _onRoomMembersStateChanged,
    );
    textEditingController.addListener(
      () => setDebouncerValue(textEditingController.text),
    );
    initializeDebouncer((searchTerm) {
      Logs().d("RemovedController::initState: $searchTerm");
      handleSearchResults(searchTerm);
    });
    super.initState();
  }

  @override
  void dispose() {
    _roomMembersSubscription?.close();
    textEditingController.dispose();
    inputFocus.dispose();
    searchUserResults.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: ChatDetailEditViewStyle.fixedWidth,
      child: RemovedView(controller: this),
    );
  }
}
