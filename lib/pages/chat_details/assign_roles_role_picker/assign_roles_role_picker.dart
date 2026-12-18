import 'package:dartz/dartz.dart' hide State;
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/config/default_power_level_member.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/app_state/room/set_permission_level_state.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/domain/usecase/room/set_permission_level_interactor.dart';
import 'package:twake_chat/pages/chat_details/assign_roles_role_picker/assign_roles_role_picker_style.dart';
import 'package:twake_chat/pages/chat_details/assign_roles_role_picker/assign_roles_role_picker_view.dart';
import 'package:twake_chat/pages/chat_details/assign_roles_role_picker/role_picker_type_enum.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class AssignRolesRolePicker extends StatefulWidget {
  final Room room;
  final List<User> assignedUsers;
  final bool isDialog;
  final RolePickerTypeEnum rolePickerType;
  final VoidCallback? onSuccess;

  const AssignRolesRolePicker({
    super.key,
    required this.room,
    required this.assignedUsers,
    this.isDialog = false,
    this.rolePickerType = RolePickerTypeEnum.none,
    this.onSuccess,
  });

  @override
  AssignRolesEditorController createState() => AssignRolesEditorController();
}

class AssignRolesEditorController extends State<AssignRolesRolePicker> {
  final responsive = getIt.get<ResponsiveUtils>();

  final ValueNotifier<DefaultPowerLevelMember?> roleSelectedNotifier =
      ValueNotifier<DefaultPowerLevelMember?>(null);

  final setPermissionLevelInteractor = getIt
      .get<SetPermissionLevelInteractor>();

  TwakeUiStatusColor? _statusColorForRoles(DefaultPowerLevelMember role) {
    final colors = TwakeUiColors.of(context);
    switch (role) {
      case DefaultPowerLevelMember.guest:
        return colors.error;
      case DefaultPowerLevelMember.member:
        return colors.info;
      case DefaultPowerLevelMember.moderator:
        return colors.warning;
      case DefaultPowerLevelMember.admin:
        return colors.success;
      default:
        return null;
    }
  }

  Color colorBackgroundForRoles(DefaultPowerLevelMember role) {
    final paper = TwakeUiColors.of(context).background.paper;
    final status = _statusColorForRoles(role);
    if (status == null) return paper;
    return Color.alphaBlend(status.main.withValues(alpha: 0.12), paper);
  }

  String subtitleForRoles(DefaultPowerLevelMember role) {
    switch (role) {
      case DefaultPowerLevelMember.guest:
        return L10n.of(context)!.canReadMessages;
      case DefaultPowerLevelMember.member:
        return L10n.of(context)!.canWriteMessagesSendReacts;
      case DefaultPowerLevelMember.moderator:
        return L10n.of(context)!.canRemoveUsersDeleteMessages;
      case DefaultPowerLevelMember.admin:
        return L10n.of(context)!.canAccessAllFeaturesAndSettings;
      default:
        return '';
    }
  }

  Widget iconForRoles(DefaultPowerLevelMember role) {
    switch (role) {
      case DefaultPowerLevelMember.guest:
        return SvgPicture.asset(
          Assets.images.icGhost.path,
          width: AssignRolesRolePickerStyle.roleIconSize,
          height: AssignRolesRolePickerStyle.roleIconSize,
          colorFilter: ColorFilter.mode(
            _statusColorForRoles(role)!.main,
            BlendMode.srcIn,
          ),
        );
      case DefaultPowerLevelMember.member:
        return Icon(
          Icons.person_outline,
          size: AssignRolesRolePickerStyle.roleIconSize,
          color: _statusColorForRoles(role)!.main,
        );
      case DefaultPowerLevelMember.moderator:
        return SvgPicture.asset(
          Assets.images.icShieldLockFill.path,
          width: AssignRolesRolePickerStyle.roleIconSize,
          height: AssignRolesRolePickerStyle.roleIconSize,
          colorFilter: ColorFilter.mode(
            _statusColorForRoles(role)!.main,
            BlendMode.srcIn,
          ),
        );
      case DefaultPowerLevelMember.admin:
        return Icon(
          Icons.star_outline,
          size: AssignRolesRolePickerStyle.roleIconSize,
          color: _statusColorForRoles(role)!.main,
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget permissionsWidgetForRoles(DefaultPowerLevelMember role) {
    switch (role) {
      case DefaultPowerLevelMember.guest:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: role
              .permissionForGuest(context)
              .map((permission) => permission.permissionViewWidget(context))
              .toList(),
        );
      case DefaultPowerLevelMember.member:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: role
              .permissionForMember(context)
              .map((permission) => permission.permissionViewWidget(context))
              .toList(),
        );
      case DefaultPowerLevelMember.moderator:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: role
              .permissionForModerator(context)
              .map((permission) => permission.permissionViewWidget(context))
              .toList(),
        );
      case DefaultPowerLevelMember.admin:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: role
              .permissionForAdmin(context)
              .map((permission) => permission.permissionViewWidget(context))
              .toList(),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  void onSelectedRole(DefaultPowerLevelMember role) {
    if (role == roleSelectedNotifier.value) {
      roleSelectedNotifier.value = null;
    } else {
      if (role != DefaultPowerLevelMember.none) {
        roleSelectedNotifier.value = role;
      } else {
        roleSelectedNotifier.value = null;
      }
    }
  }

  void onTapToDoneButton() {
    if (roleSelectedNotifier.value == null) {
      return;
    }

    final Map<User, int> userPermissionLevels = {};

    for (final user in widget.assignedUsers) {
      userPermissionLevels[user] = roleSelectedNotifier.value!.powerLevel;
    }

    setPermissionLevelInteractor
        .execute(room: widget.room, userPermissionLevels: userPermissionLevels)
        .listen((result) {
          _handleAssignRolesResult(result);
        });
  }

  void _handleAssignRolesResult(Either<Failure, Success> result) {
    result.fold(
      (failure) {
        if (failure is SetPermissionLevelFailure) {
          TwakeDialog.hideLoadingDialog(context);
          TwakeSnackBar.show(context, failure.exception.toString());
          return;
        }

        if (failure is NoPermissionFailure) {
          TwakeDialog.hideLoadingDialog(context);
          TwakeSnackBar.show(
            context,
            L10n.of(context)!.permissionErrorChangeRole,
          );
          return;
        }
      },
      (success) {
        if (success is SetPermissionLevelLoading) {
          TwakeDialog.showLoadingDialog(context);
          return;
        }

        if (success is SetPermissionLevelSuccess) {
          TwakeDialog.hideLoadingDialog(context);
          if (widget.onSuccess != null) {
            widget.onSuccess!();
          } else if (responsive.isMobile(context)) {
            Navigator.of(
              context,
            ).popUntil((route) => route.settings.name == '/assign_roles');
          } else {
            Navigator.of(context).popUntil((route) => route.isFirst);
          }

          return;
        }
      },
    );
  }

  void _handleGetDefaultPowerLevelSelected() {
    if (widget.rolePickerType == RolePickerTypeEnum.addAdminOrModerator) {
      roleSelectedNotifier.value = DefaultPowerLevelMember.moderator;
    } else {
      roleSelectedNotifier.value =
          DefaultPowerLevelMember.getDefaultPowerLevelByUsersDefault(
            usersDefault: widget.room.getUserDefaultLevel(),
          );
    }
  }

  @override
  void initState() {
    _handleGetDefaultPowerLevelSelected();
    super.initState();
  }

  @override
  void dispose() {
    roleSelectedNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(16.0)),
      ),
      child: AssignRolesRolePickerView(
        controller: this,
        isDialog: widget.isDialog,
      ),
    );
  }
}
