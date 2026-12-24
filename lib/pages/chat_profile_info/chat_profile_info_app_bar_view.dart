import 'package:dartz/dartz.dart' hide State;
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/domain/app_state/user_info/get_user_info_state.dart';
import 'package:twake_chat/domain/model/user_info/user_info.dart';
import 'package:twake_chat/pages/chat_details/chat_details_group_actions_view.dart';
import 'package:twake_chat/pages/chat_details/chat_details_group_info_background_view.dart';
import 'package:twake_chat/pages/chat_details/chat_details_group_information_view.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_details.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_style.dart';
import 'package:twake_chat/widgets/avatar/secondary_avatar.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';
import 'package:twake_chat/presentation/extensions/person_presence_extension.dart';
import 'package:twake_chat/providers/person_presence_provider.dart';
import 'package:twake_chat/pages/contacts_tab/providers/personal_contact_providers.dart';
import 'package:twake_chat/utils/string_extension.dart';
import 'package:matrix/matrix.dart' hide Contact;

class ChatProfileInfoAppBarView extends ConsumerWidget {
  const ChatProfileInfoAppBarView({
    super.key,
    this.avatarUri,
    this.displayName,
    this.matrixId,
    required this.userInfoNotifier,
    required this.isBlockedUserNotifier,
    this.onUnblockUser,
    this.onBlockUser,
    required this.blockUserLoadingNotifier,
    this.room,
    this.onLeaveChat,
    this.onReportChat,
    this.onReportUser,
    required this.groupInfoHeight,
    required this.maxGroupInfoHeight,
    required this.onChatInfoTap,
    required this.animationController,
    required this.onMessage,
    required this.onSearch,
    this.onNewChatOpen,
  });

  final Uri? avatarUri;
  final String? displayName;
  final String? matrixId;
  final ValueNotifier<Either<Failure, Success>> userInfoNotifier;
  final ValueNotifier<bool> isBlockedUserNotifier;
  final void Function()? onUnblockUser;
  final void Function()? onBlockUser;
  final ValueNotifier<bool?> blockUserLoadingNotifier;
  final Room? room;
  final void Function()? onLeaveChat;
  final VoidCallback? onReportChat;
  final VoidCallback? onReportUser;
  final double groupInfoHeight;
  final double maxGroupInfoHeight;
  final VoidCallback onChatInfoTap;
  final AnimationController animationController;
  final VoidCallback onMessage;
  final VoidCallback onSearch;
  final VoidCallback? onNewChatOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matrixId = this.matrixId;
    final presence = matrixId == null
        ? null
        : ref.watch(personPresenceProvider(matrixId)).value;
    final subtitle = presence
        ?.localizedSubtitle(L10n.of(context)!)
        .capitalize(context);
    final savedContactName = matrixId == null
        ? null
        : ref.watch(personalContactProvider(matrixId)).value?.displayName;
    return ValueListenableBuilder(
      valueListenable: userInfoNotifier,
      builder: (context, userInfo, child) {
        final userInfoModel = userInfo
            .getSuccessOrNull<GetUserInfoSuccess>()
            ?.userInfo;
        final name =
            savedContactName ?? userInfoModel?.displayName ?? displayName;
        return Column(
          children: [
            Stack(
              children: [
                Positioned.fill(
                  child: _buildAvatarWidget(
                    context: context,
                    userInfo: userInfo,
                    userInfoModel: userInfoModel,
                    name: name,
                    animationController: animationController,
                    presence: presence,
                  ),
                ),
                Positioned.fill(
                  child: ChatDetailsGroupInfoBackgroundView(
                    animationController: animationController,
                  ),
                ),
                Column(
                  children: [
                    ChatDetailsGroupInformationView(
                      height: groupInfoHeight,
                      maxHeight: maxGroupInfoHeight,
                      animationController: animationController,
                      displayName: _buildDisplayNameWidget(
                        context: context,
                        userInfo: userInfo,
                        name: name,
                      ),
                      subTitle: subtitle,
                      onTap: onChatInfoTap,
                    ),
                    ChatDetailsGroupActionsView(
                      onMessage: onMessage,
                      onSearch: onSearch,
                      animationController: animationController,
                    ),
                  ],
                ),
              ],
            ),
            ChatProfileInfoDetails(
              displayName: savedContactName ?? displayName,
              matrixId: matrixId,
              userInfoNotifier: userInfoNotifier,
              isBlockedUserNotifier: isBlockedUserNotifier,
              onUnblockUser: onUnblockUser,
              onBlockUser: onBlockUser,
              blockUserLoadingNotifier: blockUserLoadingNotifier,
              room: room,
              onLeaveChat: onLeaveChat,
              onReportChat: onReportChat,
              onReportUser: onReportUser,
              onNewChatOpen: onNewChatOpen,
            ),
          ],
        );
      },
    );
  }

  Widget _buildAvatarWidget({
    required BuildContext context,
    required Either<Failure, Success> userInfo,
    required UserInfo? userInfoModel,
    required String? name,
    required AnimationController animationController,
    required PersonPresence? presence,
  }) {
    return userInfo.fold(
      (failure) {
        return SecondaryAvatar(
          mxContent: avatarUri,
          name: name,
          fontSize: ChatProfileInfoStyle.avatarFontSize,
          presence: presence,
          presenceRingColor: ChatProfileInfoStyle.presenceRingColor(context),
          animationController: animationController,
        );
      },
      (success) {
        if (success is GettingUserInfo) {
          return SizedBox(
            width: double.infinity,
            height: ChatProfileInfoStyle.avatarHeight,
            child: Center(
              child: CupertinoActivityIndicator(
                animating: true,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          );
        }
        if (success is GetUserInfoSuccess) {
          return SecondaryAvatar(
            mxContent: userInfoModel?.avatarUrl != null
                ? Uri.tryParse(userInfoModel?.avatarUrl ?? '')
                : avatarUri,
            name: name,
            fontSize: ChatProfileInfoStyle.avatarFontSize,
            presence: presence,
            presenceRingColor: ChatProfileInfoStyle.presenceRingColor(context),
            animationController: animationController,
          );
        }
        return SecondaryAvatar(
          mxContent: avatarUri,
          name: name,
          fontSize: ChatProfileInfoStyle.avatarFontSize,
          presence: presence,
          presenceRingColor: ChatProfileInfoStyle.presenceRingColor(context),
          animationController: animationController,
        );
      },
    );
  }

  String? _buildDisplayNameWidget({
    required BuildContext context,
    required Either<Failure, Success> userInfo,
    required String? name,
  }) {
    return userInfo.fold(
      (failure) {
        return name ?? '';
      },
      (success) {
        if (success is GettingUserInfo) {
          return null;
        }
        if (success is GetUserInfoSuccess) {
          return name ?? '';
        }
        return name ?? '';
      },
    );
  }
}
