import 'package:collection/collection.dart';
import 'package:twake_chat/presentation/widget_keys/widget_keys.dart';
import 'package:dartz/dartz.dart' hide State;
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/domain/app_state/user_info/get_user_info_state.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_controller.dart';
import 'package:twake_chat/presentation/extensions/contact/unified_contact_extension.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/calendar_intent/calendar_intent_launcher.dart';
import 'package:twake_chat/pages/calendar_intent/calendar_view_page.dart';
import 'package:twake_chat/pages/chat_details/room_mobile_notifications/room_mobile_notifications_switch.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_style.dart';
import 'package:twake_chat/pages/contacts_tab/widgets/add_contact/add_contact_dialog.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/clipboard.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart' hide Contact;

class ChatProfileInfoDetails extends StatelessWidget {
  static Key get leaveChatButtonKey => ChatKeys.leaveChatButton.key;

  static Key get reportChatButtonKey => ChatKeys.reportChatButton.key;

  static Key get reportUserButtonKey => ChatKeys.reportUserButton.key;

  const ChatProfileInfoDetails({
    super.key,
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
  });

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

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: ChatProfileInfoStyle.mainPadding,
      child: Column(
        children: [
          Container(
            padding: ChatProfileInfoStyle.copiableContainerPadding,
            margin: ChatProfileInfoStyle.copiableContainerMargin,
            decoration: BoxDecoration(
              border: Border.all(
                color: LinagoraRefColors.material().neutral[90] ?? Colors.black,
              ),
              borderRadius: ChatProfileInfoStyle.copiableContainerBorderRadius,
              color: LinagoraSysColors.material().onPrimary,
            ),
            child: Column(
              children: [
                if (matrixId != null)
                  _CopiableRow(
                    svgIconPath: Assets.images.icMatrixid.path,
                    text: matrixId!,
                    title: L10n.of(context)!.username,
                  ),
                userInfoNotifier.value.fold(
                  (failure) => const SizedBox.shrink(),
                  (success) {
                    if (success is GetUserInfoSuccess) {
                      return Column(
                        children: [
                          if (success.userInfo.emails?.firstOrNull != null) ...{
                            const SizedBox(
                              height: ChatProfileInfoStyle.textSpacing,
                            ),
                            _CopiableRow(
                              materialIcon: Icons.alternate_email,
                              title: L10n.of(context)!.email,
                              text: success.userInfo.emails?.firstOrNull ?? '',
                              enableDivider: true,
                            ),
                          },
                          if (success.userInfo.phones?.firstOrNull != null) ...{
                            const SizedBox(
                              height: ChatProfileInfoStyle.textSpacing,
                            ),
                            _CopiableRow(
                              materialIcon: Icons.call,
                              title: L10n.of(context)!.phoneNumber,
                              text: success.userInfo.phones?.firstOrNull ?? '',
                            ),
                          },
                        ],
                      );
                    }

                    return const SizedBox.shrink();
                  },
                ),
                if (room?.isDirectChat == true) ...[
                  Consumer(
                    builder: (context, ref, child) => InkWell(
                      onTap: () => CalendarViewPage.open(context, ref),
                      child: child,
                    ),
                    child: const _CopiableRow(
                      materialIcon: Icons.calendar_month,
                      text: 'Open Calendar',
                      enableCopy: false,
                    ),
                  ),
                  Consumer(
                    builder: (context, ref, child) => InkWell(
                      onTap: () => CalendarIntentLauncher(ref).createEvent(
                        context,
                        email: userInfoNotifier.value.fold(
                          (_) => null,
                          (success) => success is GetUserInfoSuccess
                              ? success.userInfo.emails?.firstOrNull
                              : null,
                        ),
                      ),
                      child: child,
                    ),
                    child: const _CopiableRow(
                      materialIcon: Icons.event,
                      text: 'Create event',
                      enableCopy: false,
                    ),
                  ),
                  RoomMobileNotificationsSwitch(
                    roomId: room!.id,
                    padding: const EdgeInsets.symmetric(
                      horizontal: ChatProfileInfoStyle.iconPadding,
                    ),
                  ),
                  const SizedBox(height: ChatProfileInfoStyle.textSpacing),
                  InkWell(
                    key: reportChatButtonKey,
                    hoverColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    focusColor: Colors.transparent,
                    splashColor: Colors.transparent,
                    onTap: onReportChat,
                    child: _CopiableRow(
                      materialIcon: Icons.flag_outlined,
                      text: L10n.of(context)!.reportChat,
                      enableCopy: false,
                    ),
                  ),
                ],
                if (matrixId != null) ...[
                  const SizedBox(height: ChatProfileInfoStyle.textSpacing),
                  InkWell(
                    key: reportUserButtonKey,
                    hoverColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    focusColor: Colors.transparent,
                    splashColor: Colors.transparent,
                    onTap: onReportUser,
                    child: _CopiableRow(
                      materialIcon: Icons.person_off_outlined,
                      text: L10n.of(context)!.reportUser,
                      enableCopy: false,
                    ),
                  ),
                ],
                if (room?.isDirectChat == true) ...[
                  const SizedBox(height: ChatProfileInfoStyle.textSpacing),
                  InkWell(
                    key: leaveChatButtonKey,
                    hoverColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    focusColor: Colors.transparent,
                    splashColor: Colors.transparent,
                    onTap: onLeaveChat,
                    child: _CopiableRow(
                      materialIcon: Icons.logout_outlined,
                      text: L10n.of(context)!.leaveChat,
                      enableCopy: false,
                    ),
                  ),
                ],
                Consumer(
                  builder: (context, ref, child) {
                    final contacts =
                        ref.watch(contactsControllerProvider).asData?.value ??
                        const <UnifiedContact>[];
                    return _AddContactButton(
                      canAddContact: canAddContact(contacts),
                      matrixId: matrixId,
                      displayName: displayName,
                    );
                  },
                ),
                const SizedBox(height: ChatProfileInfoStyle.textSpacing),
                ValueListenableBuilder(
                  valueListenable: blockUserLoadingNotifier,
                  builder: (context, isLoading, child) {
                    return ValueListenableBuilder(
                      valueListenable: isBlockedUserNotifier,
                      builder: (context, isBlockedUser, child) {
                        return InkWell(
                          hoverColor: Colors.transparent,
                          highlightColor: Colors.transparent,
                          focusColor: Colors.transparent,
                          splashColor: Colors.transparent,
                          onTap: isLoading == true
                              ? null
                              : isBlockedUser
                              ? onUnblockUser
                              : onBlockUser,
                          child: _CopiableRow(
                            svgIconPath: Assets.images.icFrontHand.path,
                            enableCopy: false,
                            enableDivider: false,
                            text: isBlockedUser
                                ? L10n.of(context)!.unblockUser
                                : L10n.of(context)!.blockUser,
                            iconColor: isBlockedUser
                                ? LinagoraSysColors.material().error
                                : LinagoraSysColors.material().primary,
                            textColor: isBlockedUser
                                ? LinagoraSysColors.material().error
                                : LinagoraSysColors.material().primary,
                            actionIcon: isLoading == true
                                ? Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    child: CupertinoActivityIndicator(
                                      animating: true,
                                      color: LinagoraSysColors.material()
                                          .onSurfaceVariant,
                                    ),
                                  )
                                : null,
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  bool canAddContact(List<UnifiedContact> contacts) {
    if (PlatformInfos.isMobile || matrixId == null) return false;

    return !contacts.any(
      (contact) => contact.isAddressBookContact && contact.matrixId == matrixId,
    );
  }
}

class _CopiableRow extends StatelessWidget {
  const _CopiableRow({
    this.materialIcon,
    this.svgIconPath,
    this.iconColor,
    required this.text,
    this.title,
    this.textColor,
    this.textStyle,
    this.enableDivider = true,
    this.enableCopy = true,
    this.actionIcon,
  }) : assert(
         materialIcon != null || svgIconPath != null,
         'Either materialIcon or svgIconPath must be provided',
       );

  final IconData? materialIcon;
  final String? svgIconPath;
  final Color? iconColor;
  final String text;
  final String? title;
  final Color? textColor;
  final TextStyle? textStyle;
  final bool enableDivider;
  final bool enableCopy;
  final Widget? actionIcon;

  @override
  Widget build(BuildContext context) {
    final Widget iconWidget = materialIcon != null
        ? Icon(
            materialIcon,
            size: ChatProfileInfoStyle.iconSize,
            color: iconColor ?? LinagoraSysColors.material().tertiary,
          )
        : SvgPicture.asset(
            svgIconPath!,
            width: ChatProfileInfoStyle.iconSize,
            height: ChatProfileInfoStyle.iconSize,
            colorFilter: ColorFilter.mode(
              iconColor ?? LinagoraSysColors.material().tertiary,
              BlendMode.srcIn,
            ),
          );

    return Column(
      children: [
        Row(
          children: [
            Padding(
              padding: const EdgeInsets.all(ChatProfileInfoStyle.iconPadding),
              child: iconWidget,
            ),
            Expanded(
              child: Padding(
                padding: ChatProfileInfoStyle.textPadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title != null)
                      Text(
                        title!,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: LinagoraRefColors.material().neutral[40],
                            ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    Text(
                      text,
                      style:
                          textStyle ??
                          Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color:
                                textColor ??
                                LinagoraSysColors.material().onSurface,
                          ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
            if (actionIcon != null) actionIcon!,
            if (enableCopy)
              IconButton(
                icon: Icon(
                  Icons.content_copy,
                  size: ChatProfileInfoStyle.copyIconSize,
                  color: LinagoraRefColors.material().tertiary[40],
                ),
                color: LinagoraRefColors.material().tertiary[40],
                onPressed: () {
                  TwakeClipboard.instance.copyText(text);
                  TwakeSnackBar.show(
                    context,
                    L10n.of(context)!.copiedToClipboard,
                  );
                },
              ),
          ],
        ),
        if (enableDivider) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            height: 1,
            margin: const EdgeInsets.only(left: 48),
            color: LinagoraStateLayer(
              LinagoraSysColors.material().surfaceTint,
            ).opacityLayer3,
          ),
        ],
      ],
    );
  }
}

class _AddContactButton extends StatelessWidget {
  const _AddContactButton({
    required this.canAddContact,
    this.matrixId,
    this.displayName,
  });

  final bool canAddContact;
  final String? matrixId;
  final String? displayName;

  @override
  Widget build(BuildContext context) {
    if (!canAddContact) {
      return const SizedBox();
    }
    return Padding(
      padding: const EdgeInsets.only(top: ChatProfileInfoStyle.textSpacing),
      child: InkWell(
        hoverColor: Colors.transparent,
        highlightColor: Colors.transparent,
        focusColor: Colors.transparent,
        splashColor: Colors.transparent,
        onTap: () => showAddContactDialog(
          context,
          matrixId: matrixId,
          displayName: displayName,
        ),
        child: _CopiableRow(
          materialIcon: Icons.person_add_outlined,
          iconColor: LinagoraSysColors.material().primary,
          text: L10n.of(context)!.addToContacts,
          textStyle: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: LinagoraSysColors.material().primary,
          ),
          enableCopy: false,
        ),
      ),
    );
  }
}
