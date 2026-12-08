import 'dart:async';

import 'package:adaptive_dialog/adaptive_dialog.dart';
import 'package:dartz/dartz.dart' hide State;
import 'package:twake_chat/domain/group_info/entities/group_info_changes.dart';
import 'package:twake_chat/domain/group_info/exceptions/group_info_exception.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/domain/profile/entities/avatar_upload.dart';
import 'package:twake_chat/domain/profile/exceptions/profile_exception.dart';
import 'package:twake_chat/domain/room_access/exceptions/room_access_exception.dart';
import 'package:twake_chat/pages/chat_details/assign_roles/assign_roles.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit_context_menu_actions.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit_controller.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit_view.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit_view_style.dart';
import 'package:twake_chat/pages/chat_details/exceptions/exceptions.dart';
import 'package:twake_chat/pages/chat_details/removed/removed.dart';
import 'package:twake_chat/pages/chat_details/room_access/room_access_controller.dart';
import 'package:twake_chat/pages/chat_details/room_access/room_access_draft.dart';
import 'package:twake_chat/presentation/extensions/settings/avatar_upload_extension.dart';
import 'package:twake_chat/presentation/mixins/common_media_picker_mixin.dart';
import 'package:twake_chat/presentation/mixins/leave_chat_mixin.dart';
import 'package:twake_chat/presentation/mixins/pick_avatar_mixin.dart';
import 'package:twake_chat/presentation/mixins/single_image_picker_mixin.dart';
import 'package:twake_chat/presentation/model/pick_avatar_state.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/extension/value_notifier_extension.dart';
import 'package:twake_chat/utils/localized_exception_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/mixins/popup_menu_widget_mixin.dart';
import 'package:twake_chat/widgets/mixins/popup_menu_widget_style.dart';
import 'package:twake_chat/widgets/twake_cupertino_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/images_picker/asset_counter.dart';
import 'package:linagora_design_flutter/images_picker/images_picker_grid.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:photo_manager/photo_manager.dart' as photo_manager;
import 'package:twake_chat/providers/matrix_client_provider.dart';

class ChatDetailsEdit extends ConsumerStatefulWidget {
  final String roomId;

  const ChatDetailsEdit({super.key, required this.roomId});

  @override
  ChatDetailsEditScreenState createState() => ChatDetailsEditScreenState();
}

class ChatDetailsEditScreenState extends ConsumerState<ChatDetailsEdit>
    with
        PopupMenuWidgetMixin,
        CommonMediaPickerMixin,
        SingleImagePickerMixin,
        LeaveChatMixin,
        PickAvatarMixin {
  Room? room;

  final groupNameTextEditingController = TextEditingController();
  final groupNameEmptyNotifier = ValueNotifier<bool>(false);
  final groupNameFocusNode = FocusNode();

  final descriptionTextEditingController = TextEditingController();
  final descriptionEmptyNotifier = ValueNotifier<bool>(false);
  final descriptionFocusNode = FocusNode();
  MatrixFile? avatarFilePicker;
  photo_manager.AssetEntity? avatarAssetEntity;

  final MenuController menuController = MenuController();

  final isEditedGroupInfoNotifier = ValueNotifier<bool>(false);
  final isValidGroupNameNotifier = ValueNotifier<bool>(true);
  final roomAccessDraftNotifier = ValueNotifier(const RoomAccessDraft());

  ChatDetailsEditController get _controller =>
      ref.read(chatDetailsEditControllerProvider(widget.roomId).notifier);

  bool _isDeleteAvatar = false;

  bool get _isEditGroupName =>
      groupNameTextEditingController.text != room?.name;

  bool get _isEditDescription =>
      descriptionTextEditingController.text != room?.topic;

  bool get _isEditAvatar =>
      avatarFilePicker != null || avatarAssetEntity != null;

  bool get _enableDeleteAvatarButton =>
      (room?.avatar != null || _isEditAvatar) && !_isDeleteAvatar;

  void onBack() {
    Navigator.of(context).pop();
  }

  List<Widget> listContextMenuBuilder(BuildContext context) {
    final listAction = [
      EditChatAvatarContextMenuActions.edit,
      if (_enableDeleteAvatarButton) EditChatAvatarContextMenuActions.delete,
    ];
    final items = listAction.map((action) {
      return popupItemByTwakeAppRouter(
        context,
        action.getTitle(context),
        iconAction: action.getIcon(),
        isClearCurrentPage: false,
        onCallbackAction: () {
          menuController.close();
          _handleActionContextMenu(action);
        },
      );
    }).toList();

    return [
      for (final item in items) ...[
        item,
        if (item != items.last)
          Divider(
            height: PopupMenuWidgetStyle.dividerHeight,
            thickness: PopupMenuWidgetStyle.dividerThickness,
            color: PopupMenuWidgetStyle.defaultDividerColor(context),
          ),
      ],
    ];
  }

  void _handleActionContextMenu(EditChatAvatarContextMenuActions action) {
    switch (action) {
      case EditChatAvatarContextMenuActions.edit:
        _handleEditAvatarAction(context: context);
        break;
      case EditChatAvatarContextMenuActions.delete:
        _handleRemoveAvatarAction();
        break;
    }
  }

  void _handleEditAvatarAction({required BuildContext context}) async {
    if (PlatformInfos.isDesktop) {
      pickAvatarImageOnWeb();
      return;
    }
    final currentPermissionPhotos = await getCurrentMediaPermission(context);
    if (currentPermissionPhotos != null) {
      final imagePickerController = createImagePickerController();
      showImagePickerBottomSheet(
        context,
        currentPermissionPhotos,
        imagePickerController,
        type: photo_manager.RequestType.image,
      );
    }
  }

  ImagePickerGridController createImagePickerController() {
    final imagePickerController = ImagePickerGridController(
      AssetCounter(imagePickerMode: ImagePickerMode.single),
    );

    imagePickerController.addListener(() {
      final selectedAsset = imagePickerController.selectedAssets.firstOrNull;
      if (selectedAsset?.asset.type == photo_manager.AssetType.image) {
        if (!imagePickerController.pickFromCamera()) {
          Navigator.pop(context);
        }
        if (!isEditedGroupInfoNotifier.value) {
          isEditedGroupInfoNotifier.toggle();
        }
        if (selectedAsset != null) {
          avatarAssetEntity = selectedAsset.asset;

          pickAvatarUIState.value = Right(
            GetAvatarOnMobileUIStateSuccess(assetEntity: avatarAssetEntity),
          );
        }

        imagePickerController.removeAllSelectedItem();
      }
    });

    return imagePickerController;
  }

  void updateAvatarFilePicker(MatrixFile matrixFile) {
    if (!isEditedGroupInfoNotifier.value) {
      isEditedGroupInfoNotifier.toggle();
    }
    avatarFilePicker = matrixFile;
  }

  void _handleRemoveAvatarAction() async {
    if (avatarFilePicker != null) {
      avatarFilePicker = null;
      pickAvatarUIState.value = Right(DeleteAvatarUIStateSuccess());
      if (_isEditDescription || _isEditGroupName) {
        return;
      } else {
        isEditedGroupInfoNotifier.toggle();
      }
    }
    if (avatarAssetEntity != null) {
      avatarAssetEntity = null;
      pickAvatarUIState.value = Right(DeleteAvatarUIStateSuccess());
      if (_isEditDescription || _isEditGroupName) {
        return;
      } else {
        isEditedGroupInfoNotifier.toggle();
      }
    }
    if (room?.avatar != null) {
      pickAvatarUIState.value = Right(DeleteAvatarUIStateSuccess());
      _isDeleteAvatar = true;
      if (_isEditDescription || _isEditGroupName) {
        return;
      } else {
        isEditedGroupInfoNotifier.toggle();
      }
    }
  }

  Future<void> handleSaveAction(BuildContext context) async {
    if (groupNameFocusNode.hasFocus) groupNameFocusNode.unfocus();
    if (descriptionFocusNode.hasFocus) descriptionFocusNode.unfocus();
    TwakeDialog.showLoadingDialog(context);
    try {
      await _saveRoomAccess();
      if (!mounted) return;
      await _saveGroupInfo();
    } finally {
      if (mounted) TwakeDialog.hideLoadingDialog(context);
    }
  }

  Future<void> _saveGroupInfo() async {
    try {
      await _controller.save(
        GroupInfoChanges(
          avatar: await _avatarChange(),
          name: _isEditGroupName ? groupNameTextEditingController.text : null,
          topic: _isEditDescription
              ? descriptionTextEditingController.text
              : null,
        ),
      );
      if (!mounted) return;
      _isDeleteAvatar = false;
      _clearImageInMemory();
      isEditedGroupInfoNotifier.value = false;
    } on GroupInfoException catch (e) {
      if (!mounted) return;
      TwakeSnackBar.show(context, switch (e) {
        InvalidGroupNameException() => L10n.of(context)!.thisFieldCannotBeBlank,
        SaveGroupInfoException() ||
        EnableGroupEncryptionException() => e.cause.toLocalizedString(context),
      });
    } on ProfileException {
      if (mounted) {
        TwakeSnackBar.show(context, L10n.of(context)!.oopsSomethingWentWrong);
      }
    }
  }

  Future<GroupAvatarChange?> _avatarChange() async {
    if (_isDeleteAvatar) return const GroupAvatarChange.remove();
    if (avatarFilePicker case final file?) {
      return GroupAvatarChange.set(
        AvatarUpload.fromBytes(
          bytes: file.bytes,
          name: file.name,
          mimeType: file.mimeType,
        ),
      );
    }
    final upload = await avatarAssetEntity?.toAvatarUpload();
    return upload == null ? null : GroupAvatarChange.set(upload);
  }

  Future<void> _saveRoomAccess() async {
    try {
      await ref
          .read(roomAccessControllerProvider(widget.roomId).notifier)
          .save(roomAccessDraftNotifier.value);
      if (mounted) roomAccessDraftNotifier.value = const RoomAccessDraft();
    } on RoomAccessException catch (e) {
      if (!mounted) return;
      final l10n = L10n.of(context)!;
      TwakeSnackBar.show(context, switch (e) {
        RoomAccessEncryptedException() => l10n.roomAccessEncrypted,
        RoomAccessForbiddenException() => l10n.roomAccessForbidden,
        RoomAccessPublicPageException() => l10n.roomAccessPublicPage,
        RoomAccessRoomNotFoundException() ||
        RoomAccessSaveFailedException() => l10n.oopsSomethingWentWrong,
      });
    }
  }

  void _clearImageInMemory() {
    avatarFilePicker = null;
    avatarAssetEntity = null;
  }

  String? getErrorMessage(String content) {
    if (content == room?.name || content.trim().isNotEmpty) return null;
    return L10n.of(context)!.thisFieldCannotBeBlank;
  }

  void enableEncryption(_) async {
    if (room == null || _blocksEncryptionNow()) return;
    final l10n = L10n.of(context)!;
    if (room!.encrypted == true) {
      showOkAlertDialog(
        context: context,
        title: l10n.sorryThatsNotPossible,
        message: l10n.disableEncryptionWarning,
      );
      return;
    }
    final consent = await showOkCancelAlertDialog(
      context: context,
      title: l10n.areYouSure,
      message: l10n.enableEncryptionWarning,
      okLabel: l10n.yes,
      cancelLabel: l10n.cancel,
    );
    if (consent != OkCancelResult.ok) return;
    // The room may have become public while the dialog was open.
    if (!mounted || _blocksEncryptionNow()) return;
    await TwakeDialog.showFutureLoadingDialogFullScreen(
      future: _controller.enableEncryption,
    );
  }

  bool _blocksEncryptionNow() =>
      room?.isOpenToAnyone == true ||
      roomAccessDraftNotifier.value.blocksEncryptionOn(
        ref.read(roomAccessControllerProvider(widget.roomId)).value,
      );

  void openAssignRolesPage() {
    if (room == null) return;
    if (room!.getAssignRolesMember().isEmpty) {
      return;
    }
    Navigator.of(context).push(
      TwakeCupertinoPageRoute(
        settings: const RouteSettings(name: '/assign_roles'),
        builder: (context) {
          return AssignRoles(room: room!);
        },
      ),
    );
  }

  void openExceptionsPage() {
    if (room == null) return;
    if (room!.getExceptionsMember().isEmpty) {
      return;
    }
    Navigator.of(context).push(
      TwakeCupertinoPageRoute(
        builder: (context) {
          return Exceptions(room: room!);
        },
      ),
    );
  }

  void openRemovedPage() {
    if (room == null) return;
    if (room!.getBannedMembers().isEmpty) {
      return;
    }
    Navigator.of(context).push(
      TwakeCupertinoPageRoute(
        builder: (context) {
          return Removed(room: room!);
        },
      ),
    );
  }

  @override
  void dispose() {
    _clearImageInMemory();
    disposePickAvatarMixin();
    groupNameTextEditingController.dispose();
    descriptionTextEditingController.dispose();
    isEditedGroupInfoNotifier.dispose();
    descriptionFocusNode.dispose();
    groupNameFocusNode.dispose();
    roomAccessDraftNotifier.dispose();
    isValidGroupNameNotifier.dispose();
    groupNameEmptyNotifier.dispose();
    descriptionEmptyNotifier.dispose();
    super.dispose();
  }

  void _setupGroupNameTextEditingController() {
    groupNameTextEditingController.text = room?.name ?? '';
    groupNameEmptyNotifier.value = groupNameTextEditingController.text.isEmpty;

    groupNameTextEditingController.addListener(() {
      isValidGroupNameNotifier.value =
          getErrorMessage(groupNameTextEditingController.text) == null;
      if (_isEditAvatar) {
        return;
      }
      isEditedGroupInfoNotifier.value =
          groupNameTextEditingController.text != room?.name;
      groupNameEmptyNotifier.value =
          groupNameTextEditingController.text.isEmpty;
    });
  }

  void _setupDescriptionTextEditingController() {
    descriptionTextEditingController.text = room?.topic ?? '';
    descriptionEmptyNotifier.value =
        descriptionTextEditingController.text.isEmpty;

    descriptionTextEditingController.addListener(() {
      if (_isEditAvatar) {
        return;
      }

      descriptionEmptyNotifier.value =
          descriptionTextEditingController.text.isEmpty;
      isEditedGroupInfoNotifier.value =
          descriptionTextEditingController.text != room?.topic;
    });
  }

  @override
  void initState() {
    room = ref.read(matrixClientProvider).getRoomById(widget.roomId);
    _setupGroupNameTextEditingController();
    _setupDescriptionTextEditingController();
    listenToPickAvatarUIState(context);
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: ChatDetailEditViewStyle.fixedWidth,
      child: ChatDetailsEditView(this),
    );
  }
}
