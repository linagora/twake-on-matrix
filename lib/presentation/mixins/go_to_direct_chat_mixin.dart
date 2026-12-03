import 'package:twake_chat/domain/direct_chat/usecases/find_direct_chat_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact_constant.dart';
import 'package:twake_chat/presentation/model/search/presentation_search.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import 'package:matrix/matrix.dart';

mixin GoToDraftChatMixin {
  void onSearchItemTap({
    required BuildContext context,
    required String path,
    required PresentationSearch presentationSearch,
  }) async {
    if (presentationSearch is ContactPresentationSearch) {
      onContactTap(
        context: context,
        path: path,
        contactPresentationSearch: presentationSearch,
      );
    } else if (presentationSearch is RecentChatPresentationSearch) {
      onRecentChatTap(
        context: context,
        path: path,
        recentChatPresentationSearch: presentationSearch,
      );
    }
  }

  Future<void> onContactTap({
    required BuildContext context,
    required String path,
    required ContactPresentationSearch contactPresentationSearch,
    bool isInvitationLink = false,
  }) async {
    final matrixId = contactPresentationSearch.matrixId;
    if (matrixId == null || matrixId.isEmpty) return;
    final findDirectChat = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(findDirectChatUseCaseProvider);
    final found = await TwakeDialog.showFutureLoadingDialogFullScreen(
      future: () => findDirectChat.execute(contactMxId: matrixId),
    );
    if (!context.mounted || found.error != null) return;
    final roomId = found.result;
    if (roomId == null) {
      goToDraftChat(
        context: context,
        path: path,
        contactPresentationSearch: contactPresentationSearch,
        isInvitationLink: isInvitationLink,
      );
    } else {
      context.go('/$path/$roomId');
    }
  }

  void onRecentChatTap({
    required BuildContext context,
    required String path,
    required RecentChatPresentationSearch recentChatPresentationSearch,
  }) {
    Logs().d(
      'GoToDraftChatMixin::onRecentChatTap() - MatrixID: ${recentChatPresentationSearch.id}',
    );
    context.go('/$path/${recentChatPresentationSearch.id}');
  }

  void goToDraftChat({
    required BuildContext context,
    required String path,
    required ContactPresentationSearch contactPresentationSearch,
    bool isInvitationLink = false,
  }) {
    if (contactPresentationSearch.matrixId ==
        ProviderScope.containerOf(
          context,
          listen: false,
        ).read(matrixClientProvider).userID) {
      TwakeSnackBar.show(context, L10n.of(context)!.cannotCreateChatWithSelf);
      if (isInvitationLink) {
        context.go('/rooms');
      }
      return;
    }

    if (contactPresentationSearch.matrixId != null) {
      Router.neglect(
        context,
        () => context.push(
          '/$path/draftChat',
          extra: {
            PresentationContactConstant.receiverId:
                contactPresentationSearch.matrixId!,
            PresentationContactConstant.displayName:
                contactPresentationSearch.displayName ?? '',
            PresentationContactConstant.status: '',
          },
        ),
      );
    }
  }
}
