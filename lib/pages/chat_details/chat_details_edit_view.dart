import 'package:dartz/dartz.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit_category.dart';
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
  final ChatDetailsEditController controller;

  const ChatDetailsEditView(this.controller, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final access = ref
        .watch(roomAccessControllerProvider(controller.widget.roomId))
        .value;
    if (controller.room == null) {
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
          onTap: controller.onBack,
          icon: Icons.arrow_back_ios,
        ),
        enableLeftTitle: true,
        centerTitle: true,
        withDivider: true,
        actions: [
          ValueListenableBuilder(
            valueListenable: controller.roomAccessDraftNotifier,
            builder: (context, draft, _) => ValueListenableBuilder(
              valueListenable: controller.isValidGroupNameNotifier,
              builder: (context, isValid, child) {
                return ValueListenableBuilder(
                  valueListenable: controller.isEditedGroupInfoNotifier,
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
                      onPressed: () => controller.handleSaveAction(context),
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
                            updateGroupAvatarNotifier:
                                controller.pickAvatarUIState,
                            room: controller.room!,
                            onImageLoaded: controller.updateAvatarFilePicker,
                          ),
                        ),
                      ),
                    ),
                    if (controller.room?.canChangeRoomAvatar == true)
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: ValueListenableBuilder(
                          valueListenable: controller.isEditedGroupInfoNotifier,
                          builder: (context, _, __) {
                            return MenuAnchor(
                              controller: controller.menuController,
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
                              menuChildren: controller.listContextMenuBuilder(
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
                  _GroupNameField(controller: controller),
                  const SizedBox(height: ChatDetailEditViewStyle.textFieldsGap),
                  _DescriptionField(controller: controller),
                  const SizedBox(height: 20),
                  ListenableBuilder(
                    listenable: Listenable.merge([
                      controller.isRoomEnabledEncryptionNotifier,
                      controller.roomAccessDraftNotifier,
                    ]),
                    builder: (context, child) {
                      // A space is no conversation: nothing to encrypt.
                      if (controller.room?.isSpace == true) {
                        return const SizedBox.shrink();
                      }
                      final isRoomEnabledEncryption =
                          controller.isRoomEnabledEncryptionNotifier.value;
                      final isPublic =
                          controller.room?.isOpenToAnyone == true ||
                          controller.roomAccessDraftNotifier.value
                              .blocksEncryptionOn(access);
                      final canEnableEncryption =
                          controller.room?.encrypted == false &&
                          controller.room?.canEnableEncryption == true &&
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
                          L10n.of(context)!.encryption,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                        ),
                        subtitle: Text(
                          isPublic && !isRoomEnabledEncryption
                              ? l10n.encryptionUnavailableInPublicRoom
                              : l10n.yourDataIsEncryptedForSecurity,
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
                                      controller.enableEncryption(context);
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
            ScribeRoomSetting(roomId: controller.widget.roomId),
            RoomAccessSection(
              roomId: controller.widget.roomId,
              draft: controller.roomAccessDraftNotifier,
            ),
            if (controller.room?.canAssignRoles == true)
              StreamBuilder(
                stream: controller.room?.powerLevelsChanged,
                builder: (context, snapshot) {
                  return Column(
                    children: [
                      ChatDetailsEditCategory(title: l10n.administration),
                      ChatDetailsEditOption(
                        title: L10n.of(context)!.assignRoles,
                        counterText:
                            '${controller.room?.getAssignRolesMember().length}',
                        subtitleColor:
                            LinagoraRefColors.material().tertiary[30],
                        leading: Icons.admin_panel_settings_outlined,
                        titleColor: Theme.of(context).colorScheme.onSurface,
                        leadingIconColor: Theme.of(
                          context,
                        ).colorScheme.onSurface,
                        onTap: controller.openAssignRolesPage,
                      ),
                      if (controller.room?.getExceptionsMember().isNotEmpty ==
                          true)
                        ChatDetailsEditOption(
                          title: L10n.of(context)!.exceptions,
                          counterText:
                              '${controller.room?.getExceptionsMember().length}',
                          subtitleColor:
                              LinagoraRefColors.material().tertiary[30],
                          leading: Icons.people_outlined,
                          titleColor: Theme.of(context).colorScheme.onSurface,
                          leadingIconColor: Theme.of(
                            context,
                          ).colorScheme.onSurface,
                          onTap: controller.openExceptionsPage,
                        ),
                      if (controller.room?.getBannedMembers().isNotEmpty ==
                          true)
                        ChatDetailsEditOption(
                          title: L10n.of(context)!.removedUsers,
                          counterText:
                              '${controller.room?.getBannedMembers().length}',
                          subtitleColor:
                              LinagoraRefColors.material().tertiary[30],
                          leading: Icons.block,
                          titleColor: Theme.of(context).colorScheme.onSurface,
                          leadingIconColor: Theme.of(
                            context,
                          ).colorScheme.onSurface,
                          onTap: controller.openRemovedPage,
                        ),
                    ],
                  );
                },
              ),
            if (!controller.isSupportChat) ...[
              ChatDetailsEditCategory(title: l10n.dangerZone),
              ChatDetailsEditOption(
                title: controller.room?.isSpace == true
                    ? L10n.of(context)!.spaceLeave
                    : L10n.of(context)!.commandHint_leave,
                subtitle: controller.room?.isSpace == true
                    ? L10n.of(context)!.spaceLeaveSubtitle
                    : L10n.of(context)!.leaveGroupSubtitle,
                leading: Icons.logout_outlined,
                titleColor: Theme.of(context).colorScheme.error,
                leadingIconColor: Theme.of(context).colorScheme.error,
                onTap: () => controller.leaveChat(context, controller.room),
              ),
              DeleteGroupOption(
                roomId: controller.widget.roomId,
                groupName:
                    controller.room?.getLocalizedDisplayname(
                      MatrixLocals(l10n),
                    ) ??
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
  const _GroupNameField({required this.controller});

  final ChatDetailsEditController controller;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: controller.isValidGroupNameNotifier,
      builder: (context, value, _) {
        final l10n = L10n.of(context)!;
        final canChangeRoomName = controller.room?.canChangeRoomName ?? false;
        return TextField(
          enabled: canChangeRoomName,
          style: ChatDetailEditViewStyle.textFieldStyle(context),
          controller: controller.groupNameTextEditingController,
          contextMenuBuilder: mobileTwakeContextMenuBuilder,
          focusNode: controller.groupNameFocusNode,
          onTapOutside: (_) {
            controller.groupNameFocusNode.unfocus();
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
            errorText: controller.getErrorMessage(
              controller.groupNameTextEditingController.text,
            ),
            suffixIcon: ValueListenableBuilder<bool>(
              valueListenable: controller.groupNameEmptyNotifier,
              builder: (context, isGroupNameEmpty, child) {
                if (controller.room?.canChangeRoomName == false) {
                  return child!;
                }
                if (isGroupNameEmpty) {
                  return child!;
                }
                return IconButton(
                  onPressed: () =>
                      controller.groupNameTextEditingController.clear(),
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
  const _DescriptionField({required this.controller});

  final ChatDetailsEditController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final canChangeTopic = controller.room?.canChangeTopic ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          enabled: canChangeTopic,
          style: ChatDetailEditViewStyle.textFieldStyle(context),
          controller: controller.descriptionTextEditingController,
          contextMenuBuilder: mobileTwakeContextMenuBuilder,
          focusNode: controller.descriptionFocusNode,
          onTapOutside: (_) {
            controller.descriptionFocusNode.unfocus();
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
              valueListenable: controller.descriptionEmptyNotifier,
              builder: (context, isDescriptionEmpty, child) {
                if (controller.room?.canChangeTopic == false) {
                  return child!;
                }

                if (isDescriptionEmpty) {
                  return child!;
                }

                return IconButton(
                  onPressed: () =>
                      controller.descriptionTextEditingController.clear(),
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
