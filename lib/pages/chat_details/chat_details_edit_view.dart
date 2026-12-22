import 'package:dartz/dartz.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit_category.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit_controller.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit_option.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit_view_style.dart';
import 'package:twake_chat/pages/chat_details/delete_group/delete_group_option.dart';
import 'package:twake_chat/pages/chat_details/room_access/room_access_controller.dart';
import 'package:twake_chat/pages/chat_details/room_access/room_access_section.dart';
import 'package:twake_chat/presentation/model/pick_avatar_state.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/context_menu_builder_ios_paste_without_permission.dart';
import 'package:twake_chat/widgets/mixins/popup_menu_widget_style.dart';
import 'package:twake_chat/widgets/stream_image_view.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';
import 'package:twake_chat/pages/scribe/widgets/scribe_room_setting.dart';

class ChatDetailsEditView extends ConsumerWidget {
  final ChatDetailsEditScreenState screen;

  const ChatDetailsEditView(this.screen, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final access = ref
        .watch(roomAccessControllerProvider(screen.widget.roomId))
        .value;
    final editState = ref.watch(
      chatDetailsEditControllerProvider(screen.widget.roomId),
    );
    if (screen.room == null) {
      return Scaffold(
        backgroundColor: LinagoraSysColors.material().onPrimary,
        appBar: AppBar(
          backgroundColor: LinagoraSysColors.material().onPrimary,
          title: Text(L10n.of(context)!.oopsSomethingWentWrong),
        ),
        body: Center(
          child: Text(L10n.of(context)!.youAreNoLongerParticipatingInThisChat),
        ),
      );
    }

    return Scaffold(
      backgroundColor: LinagoraSysColors.material().onPrimary,
      resizeToAvoidBottomInset: false,
      appBar: TwakeAppBar(
        title: L10n.of(context)!.edit,
        leading: TwakeIconButton(
          paddingAll: 8,
          splashColor: Colors.transparent,
          hoverColor: Colors.transparent,
          highlightColor: Colors.transparent,
          onTap: screen.onBack,
          icon: Icons.arrow_back_ios,
        ),
        enableLeftTitle: true,
        centerTitle: true,
        withDivider: true,
        actions: [
          ValueListenableBuilder(
            valueListenable: screen.roomAccessDraftNotifier,
            builder: (context, draft, _) => ValueListenableBuilder(
              valueListenable: screen.isValidGroupNameNotifier,
              builder: (context, isValid, child) {
                return ValueListenableBuilder(
                  valueListenable: screen.isEditedGroupInfoNotifier,
                  builder: (context, value, child) {
                    if ((!value && !draft.isDirtyOn(access)) || !isValid) {
                      return const SizedBox.shrink();
                    }
                    return child!;
                  },
                  child: Padding(
                    padding: ChatDetailEditViewStyle.doneIconPadding,
                    child: IconButton(
                      highlightColor: Colors.transparent,
                      hoverColor: Colors.transparent,
                      splashColor: Colors.transparent,
                      onPressed: () => screen.handleSaveAction(context),
                      icon: const Icon(Icons.done),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
        context: context,
      ),
      body: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            Padding(
              padding: ChatDetailEditViewStyle.editAvatarPadding,
              child: Center(
                child: Stack(
                  children: [
                    Padding(
                      padding: ChatDetailEditViewStyle.avatarPadding,
                      child: SizedBox(
                        width: ChatDetailEditViewStyle.avatarSize(context),
                        height: ChatDetailEditViewStyle.avatarSize(context),
                        child: Hero(
                          tag: 'content_banner',
                          child: _AvatarBuilder(
                            updateGroupAvatarNotifier: screen.pickAvatarUIState,
                            room: screen.room!,
                            onImageLoaded: screen.updateAvatarFilePicker,
                          ),
                        ),
                      ),
                    ),
                    if (screen.room?.canChangeRoomAvatar == true)
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: ValueListenableBuilder(
                          valueListenable: screen.isEditedGroupInfoNotifier,
                          builder: (context, _, __) {
                            return MenuAnchor(
                              controller: screen.menuController,
                              style: MenuStyle(
                                padding: const WidgetStatePropertyAll(
                                  EdgeInsets.zero,
                                ),
                                shape: WidgetStatePropertyAll(
                                  RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      PopupMenuWidgetStyle.menuBorderRadius,
                                    ),
                                  ),
                                ),
                                backgroundColor: WidgetStatePropertyAll(
                                  PopupMenuWidgetStyle.defaultMenuColor(
                                    context,
                                  ),
                                ),
                              ),
                              alignmentOffset:
                                  ChatDetailEditViewStyle.contextMenuAlignmentOffset(
                                    context,
                                  ),
                              builder:
                                  (
                                    BuildContext context,
                                    MenuController menuController,
                                    Widget? child,
                                  ) {
                                    return Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onPrimary,
                                      ),
                                      padding: ChatDetailEditViewStyle
                                          .editIconPadding,
                                      child: ElevatedButton(
                                        onPressed: () => {
                                          menuController.isOpen
                                              ? menuController.close()
                                              : menuController.open(),
                                        },
                                        style: ButtonStyle(
                                          shape: WidgetStateProperty.all(
                                            const CircleBorder(),
                                          ),
                                          padding: WidgetStateProperty.all(
                                            ChatDetailEditViewStyle
                                                .editIconMaterialPadding,
                                          ),
                                          iconColor: WidgetStateProperty.all(
                                            Theme.of(
                                              context,
                                            ).colorScheme.onPrimary,
                                          ),
                                          backgroundColor:
                                              WidgetStateProperty.all(
                                                Theme.of(
                                                  context,
                                                ).colorScheme.primary,
                                              ),
                                        ),
                                        child: const Icon(
                                          Icons.edit_outlined,
                                          size: ChatDetailEditViewStyle
                                              .editIconSize,
                                        ),
                                      ),
                                    );
                                  },
                              menuChildren: screen.listContextMenuBuilder(
                                context,
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(
              height: ChatDetailEditViewStyle.avatarAndTextFieldsGap,
            ),
            Padding(
              padding: ChatDetailEditViewStyle.editAvatarPadding,
              child: Column(
                children: [
                  _GroupNameField(screen: screen),
                  const SizedBox(height: ChatDetailEditViewStyle.textFieldsGap),
                  _DescriptionField(screen: screen),
                  const SizedBox(height: 20),
                  ValueListenableBuilder(
                    valueListenable: screen.roomAccessDraftNotifier,
                    builder: (context, _, _) {
                      // A space is no conversation: nothing to encrypt.
                      if (screen.room?.isSpace == true) {
                        return const SizedBox.shrink();
                      }
                      final isRoomEnabledEncryption = editState.isEncrypted;
                      final isPublic =
                          screen.room?.isOpenToAnyone == true ||
                          screen.roomAccessDraftNotifier.value
                              .blocksEncryptionOn(access);
                      final canEnableEncryption =
                          screen.room?.encrypted == false &&
                          screen.room?.canEnableEncryption == true &&
                          !isPublic;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                        ),
                        leading: SvgPicture.asset(
                          Assets.images.icShieldLockFill.path,
                          width: 24,
                          height: 24,
                          colorFilter: ColorFilter.mode(
                            Theme.of(context).colorScheme.onSurfaceVariant,
                            BlendMode.srcIn,
                          ),
                        ),
                        title: Text(
                          l10n.encryption,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                        ),
                        subtitle: Text(
                          isRoomEnabledEncryption
                              ? l10n.yourDataIsEncryptedForSecurity
                              : isPublic
                              ? l10n.encryptionUnavailableInPublicRoom
                              : l10n.encryptionNotEnabled,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: LinagoraSysColors.material().tertiary,
                              ),
                        ),
                        trailing: SizedBox(
                          width: 38,
                          height: 24,
                          child: FittedBox(
                            fit: BoxFit.fill,
                            child: Switch(
                              activeTrackColor: !canEnableEncryption
                                  ? LinagoraStateLayer(
                                      LinagoraSysColors.material().onSurface,
                                    ).opacityLayer3
                                  : Theme.of(context).colorScheme.primary,
                              value: isRoomEnabledEncryption,
                              onChanged: canEnableEncryption
                                  ? (value) {
                                      if (!value) return;
                                      screen.enableEncryption(context);
                                    }
                                  : null,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
            ScribeRoomSetting(roomId: screen.widget.roomId),
            RoomAccessSection(
              roomId: screen.widget.roomId,
              draft: screen.roomAccessDraftNotifier,
            ),
            if (screen.room?.canAssignRoles == true)
              StreamBuilder(
                stream: screen.room?.powerLevelsChanged,
                builder: (context, snapshot) {
                  return Column(
                    children: [
                      ChatDetailsEditCategory(title: l10n.administration),
                      ChatDetailsEditOption(
                        title: L10n.of(context)!.assignRoles,
                        counterText:
                            '${screen.room?.getAssignRolesMember().length}',
                        subtitleColor:
                            LinagoraRefColors.material().tertiary[30],
                        leading: Icons.admin_panel_settings_outlined,
                        titleColor: Theme.of(context).colorScheme.onSurface,
                        leadingIconColor: Theme.of(
                          context,
                        ).colorScheme.onSurface,
                        onTap: screen.openAssignRolesPage,
                      ),
                      if (screen.room?.getExceptionsMember().isNotEmpty == true)
                        ChatDetailsEditOption(
                          title: L10n.of(context)!.exceptions,
                          counterText:
                              '${screen.room?.getExceptionsMember().length}',
                          subtitleColor:
                              LinagoraRefColors.material().tertiary[30],
                          leading: Icons.people_outlined,
                          titleColor: Theme.of(context).colorScheme.onSurface,
                          leadingIconColor: Theme.of(
                            context,
                          ).colorScheme.onSurface,
                          onTap: screen.openExceptionsPage,
                        ),
                      if (screen.room?.getBannedMembers().isNotEmpty == true)
                        ChatDetailsEditOption(
                          title: L10n.of(context)!.removedUsers,
                          counterText:
                              '${screen.room?.getBannedMembers().length}',
                          subtitleColor:
                              LinagoraRefColors.material().tertiary[30],
                          leading: Icons.block,
                          titleColor: Theme.of(context).colorScheme.onSurface,
                          leadingIconColor: Theme.of(
                            context,
                          ).colorScheme.onSurface,
                          onTap: screen.openRemovedPage,
                        ),
                    ],
                  );
                },
              ),
            if (!editState.isSupportChat) ...[
              ChatDetailsEditCategory(title: l10n.dangerZone),
              ChatDetailsEditOption(
                title: screen.room?.isSpace == true
                    ? L10n.of(context)!.spaceLeave
                    : L10n.of(context)!.commandHint_leave,
                subtitle: screen.room?.isSpace == true
                    ? L10n.of(context)!.spaceLeaveSubtitle
                    : L10n.of(context)!.leaveGroupSubtitle,
                leading: Icons.logout_outlined,
                titleColor: Theme.of(context).colorScheme.error,
                leadingIconColor: Theme.of(context).colorScheme.error,
                onTap: () => screen.leaveChat(context, screen.room),
              ),
              DeleteGroupOption(
                roomId: screen.widget.roomId,
                groupName:
                    screen.room?.getLocalizedDisplayname(MatrixLocals(l10n)) ??
                    '',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AvatarBuilder extends StatelessWidget {
  final ValueNotifier<Either<Failure, Success>> updateGroupAvatarNotifier;
  final Room room;
  final Function(MatrixFile) onImageLoaded;

  const _AvatarBuilder({
    required this.updateGroupAvatarNotifier,
    required this.room,
    required this.onImageLoaded,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: updateGroupAvatarNotifier,
      builder: (context, value, child) => value.fold(
        (failure) {
          if (failure is GetAvatarBigSizeUIStateFailure ||
              failure is GetAvatarUIStateFailure) {
            return child!;
          }
          return const SizedBox();
        },
        (success) {
          if (PlatformInfos.isMobile) {
            if (success is GetAvatarOnMobileUIStateSuccess) {
              if (success.assetEntity == null) {
                return child!;
              }
              return ClipOval(
                child: SizedBox.fromSize(
                  size: const Size.fromRadius(
                    ChatDetailEditViewStyle.avatarRadiusForMobile,
                  ),
                  child: AssetEntityImage(
                    success.assetEntity!,
                    thumbnailSize: const ThumbnailSize(
                      ChatDetailEditViewStyle.thumbnailSizeWidth,
                      ChatDetailEditViewStyle.thumbnailSizeHeight,
                    ),
                    fit: BoxFit.cover,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress != null &&
                          loadingProgress.cumulativeBytesLoaded !=
                              loadingProgress.expectedTotalBytes) {
                        return const Center(
                          child: CircularProgressIndicator.adaptive(),
                        );
                      }
                      return child;
                    },
                    errorBuilder: (context, error, stackTrace) {
                      return const Center(child: Icon(Icons.error_outline));
                    },
                  ),
                ),
              );
            }

            if (success is DeleteAvatarUIStateSuccess) {
              return Avatar(
                fontSize: ChatDetailEditViewStyle.avatarFontSize,
                name: room.getLocalizedDisplayname(
                  MatrixLocals(L10n.of(context)!),
                ),
                size: ChatDetailEditViewStyle.avatarSize(context),
              );
            }
          }

          if (PlatformInfos.isDesktop) {
            if (success is GetAvatarOnWebUIStateSuccess) {
              if (success.matrixFile == null) {
                return child!;
              }
              return ClipOval(
                child: SizedBox.fromSize(
                  size: const Size.fromRadius(
                    ChatDetailEditViewStyle.avatarRadiusForWeb,
                  ),
                  child: StreamImageViewer(
                    matrixFile: success.matrixFile!,
                    onImageLoaded: onImageLoaded,
                  ),
                ),
              );
            }

            if (success is DeleteAvatarUIStateSuccess) {
              return Avatar(
                fontSize: ChatDetailEditViewStyle.avatarFontSize,
                name: room.getLocalizedDisplayname(
                  MatrixLocals(L10n.of(context)!),
                ),
                size: ChatDetailEditViewStyle.avatarSize(context),
              );
            }
          }
          return child!;
        },
      ),
      child: Avatar(
        fontSize: ChatDetailEditViewStyle.avatarFontSize,
        mxContent: room.avatar,
        name: room.getLocalizedDisplayname(MatrixLocals(L10n.of(context)!)),
        size: ChatDetailEditViewStyle.avatarSize(context),
      ),
    );
  }
}

class _GroupNameField extends StatelessWidget {
  const _GroupNameField({required this.screen});

  final ChatDetailsEditScreenState screen;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: screen.isValidGroupNameNotifier,
      builder: (context, value, _) {
        final l10n = L10n.of(context)!;
        final canChangeRoomName = screen.room?.canChangeRoomName ?? false;
        return TextField(
          enabled: canChangeRoomName,
          style: ChatDetailEditViewStyle.textFieldStyle(context),
          controller: screen.groupNameTextEditingController,
          contextMenuBuilder: mobileTwakeContextMenuBuilder,
          focusNode: screen.groupNameFocusNode,
          onTapOutside: (_) {
            screen.groupNameFocusNode.unfocus();
          },
          decoration: InputDecoration(
            border: OutlineInputBorder(
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.shadow,
              ),
            ),
            labelText: l10n.groupName,
            labelStyle: ChatDetailEditViewStyle.textFieldLabelStyle(context),
            floatingLabelBehavior: FloatingLabelBehavior.always,
            hintText: canChangeRoomName ? l10n.enterGroupName : null,
            hintStyle: ChatDetailEditViewStyle.textFieldHintStyle(context),
            contentPadding: ChatDetailEditViewStyle.contentPadding,
            errorText: screen.getErrorMessage(
              screen.groupNameTextEditingController.text,
            ),
            suffixIcon: ValueListenableBuilder<bool>(
              valueListenable: screen.groupNameEmptyNotifier,
              builder: (context, isGroupNameEmpty, child) {
                if (screen.room?.canChangeRoomName == false) {
                  return child!;
                }
                if (isGroupNameEmpty) {
                  return child!;
                }
                return IconButton(
                  onPressed: () =>
                      screen.groupNameTextEditingController.clear(),
                  icon: Icon(
                    Icons.cancel_outlined,
                    size: ChatDetailEditViewStyle.clearIconSize,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                );
              },
              child: const SizedBox.shrink(),
            ),
          ),
        );
      },
    );
  }
}

class _DescriptionField extends StatelessWidget {
  const _DescriptionField({required this.screen});

  final ChatDetailsEditScreenState screen;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final canChangeTopic = screen.room?.canChangeTopic ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          enabled: canChangeTopic,
          style: ChatDetailEditViewStyle.textFieldStyle(context),
          controller: screen.descriptionTextEditingController,
          contextMenuBuilder: mobileTwakeContextMenuBuilder,
          focusNode: screen.descriptionFocusNode,
          onTapOutside: (_) {
            screen.descriptionFocusNode.unfocus();
          },
          decoration: InputDecoration(
            border: OutlineInputBorder(
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.shadow,
              ),
            ),
            labelText: l10n.description,
            labelStyle: ChatDetailEditViewStyle.textFieldLabelStyle(context),
            floatingLabelBehavior: FloatingLabelBehavior.always,
            hintText: canChangeTopic ? l10n.addDescription : null,
            hintStyle: ChatDetailEditViewStyle.textFieldHintStyle(context),
            contentPadding: ChatDetailEditViewStyle.contentPadding,
            suffixIcon: ValueListenableBuilder<bool>(
              valueListenable: screen.descriptionEmptyNotifier,
              builder: (context, isDescriptionEmpty, child) {
                if (screen.room?.canChangeTopic == false) {
                  return child!;
                }

                if (isDescriptionEmpty) {
                  return child!;
                }

                return IconButton(
                  onPressed: () =>
                      screen.descriptionTextEditingController.clear(),
                  icon: Icon(
                    Icons.cancel_outlined,
                    size: ChatDetailEditViewStyle.clearIconSize,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                );
              },
              child: const SizedBox.shrink(),
            ),
          ),
        ),
        const SizedBox(height: 2.0),
        Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Text(
            l10n.descriptionHelper,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
