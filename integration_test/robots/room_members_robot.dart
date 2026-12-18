import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:patrol/patrol.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/assign_roles/assign_roles_view.dart';
import 'package:twake_chat/pages/chat_details/assign_roles_member_picker/assign_roles_member_picker_view.dart';
import 'package:twake_chat/pages/chat_details/assign_roles_role_picker/assign_roles_role_picker_view.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit_view.dart';
import 'package:twake_chat/pages/chat_details/chat_details_view.dart';
import 'package:twake_chat/pages/chat_details/exceptions/exceptions_view.dart';
import 'package:twake_chat/pages/chat_details/participant_list_item/mobile_context_menu_overlay.dart';
import 'package:twake_chat/pages/chat_details/removed/removed_view.dart';

import '../base/core_robot.dart';

const _serverTimeout = Duration(seconds: 30);

/// The members tab of Group info, its long-press menu, and the Removed Users,
/// Assign roles and Exceptions pages reached from Edit.
class RoomMembersRobot extends CoreRobot {
  RoomMembersRobot(super.$);

  L10n get _l10n => L10n.of($.tester.element(find.byType(Scaffold).last))!;

  PatrolFinder member(String matrixId) =>
      $(ChatDetailsView).$(find.byKey(ValueKey<String>(matrixId)));

  Future<void> expectMember(String matrixId) =>
      $.waitUntilVisible(member(matrixId), timeout: _serverTimeout);

  Future<void> expectNoMember(String matrixId) =>
      waitUntilAbsent($, member(matrixId), timeout: _serverTimeout);

  Future<void> expectRole(String matrixId, String role) =>
      $.waitUntilVisible(member(matrixId).$(role), timeout: _serverTimeout);

  Future<void> _chooseFromMenu(String matrixId, String action) async {
    await expectMember(matrixId);
    await member(matrixId).longPress();
    // The menu is pushed on its own route, above the overlay.
    await $.waitUntilExists($(MobileContextMenuOverlay));
    final item = $(action).last;
    await $.waitUntilVisible(item);
    await item.tap();
  }

  Future<void> promoteToAdmin(String matrixId) async {
    await _chooseFromMenu(matrixId, _l10n.promoteToAdmin);
    await expectRole(matrixId, _l10n.admin);
  }

  /// Starts the selection from the first member's menu, then taps the others.
  Future<void> removeTogether(List<String> matrixIds) async {
    await _chooseFromMenu(matrixIds.first, _l10n.select);
    for (final matrixId in matrixIds.skip(1)) {
      await member(matrixId).tap();
    }
    await $(ChatDetailsView).$(_l10n.removeMember).tap();
    for (final matrixId in matrixIds) {
      await expectNoMember(matrixId);
    }
  }

  Future<void> _openFromEdit(String option, Type page) async {
    await $(
      ChatDetailsView,
    ).$(TextButton).containing(find.text(_l10n.edit)).tap();
    await $.waitUntilVisible($(ChatDetailsEditView));
    await $(ChatDetailsEditView).$(option).scrollTo().tap();
    await $.waitUntilVisible($(page));
  }

  Future<void> openRemovedUsers() =>
      _openFromEdit(_l10n.removedUsers, RemovedView);

  Future<void> openAssignRoles() =>
      _openFromEdit(_l10n.assignRoles, AssignRolesView);

  Future<void> openExceptions() =>
      _openFromEdit(_l10n.exceptions, ExceptionsView);

  PatrolFinder _removedRow(String displayName) =>
      $(RemovedView).$(TwakeListItem).containing(find.text(displayName));

  Future<void> unban(String displayName) async {
    await $.waitUntilVisible(_removedRow(displayName), timeout: _serverTimeout);
    await _removedRow(displayName).$(_l10n.unban).tap();
    await waitUntilAbsent($, _removedRow(displayName), timeout: _serverTimeout);
  }

  String get adminRole => _l10n.admin;
  String get moderatorRole => _l10n.moderator;
  String get memberRole => _l10n.member;
  String get readOnlyRole => _l10n.readOnly;

  PatrolFinder _row(Type page, String matrixId) =>
      $(page).$(TwakeListItem).containing(find.text(matrixId));

  Future<void> expectRoleOnPage(Type page, String matrixId, String role) =>
      $.waitUntilVisible(_row(page, matrixId).$(role), timeout: _serverTimeout);

  Future<void> expectNotOnPage(Type page, String matrixId) async {
    await $.waitUntilVisible($(page));
    await waitUntilAbsent($, _row(page, matrixId), timeout: _serverTimeout);
  }

  /// Opens the quick role picker from the role shown on the member's row.
  Future<void> pickRoleQuickly(
    Type page,
    String matrixId, {
    required String from,
    required String to,
  }) async {
    await expectRoleOnPage(page, matrixId, from);
    await _hideKeyboard();
    await _row(page, matrixId).$(from).tap();
    final choice = $(BottomSheet).$(to);
    await $.waitUntilVisible(choice);
    await choice.tap();
  }

  /// The search field of Exceptions takes the focus on open: the sheet would
  /// otherwise open while the keyboard closes. The keyboard may not have
  /// started to show yet, so the inset must stay at 0 for a while.
  Future<void> _hideKeyboard() async {
    final end = DateTime.now().add(_serverTimeout);
    var closedSince = DateTime.now();
    while (DateTime.now().difference(closedSince) <
        const Duration(seconds: 1)) {
      if (DateTime.now().isAfter(end)) {
        throw TimeoutException('The keyboard is still open');
      }
      FocusManager.instance.primaryFocus?.unfocus();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await $.pump();
      if ($.tester.view.viewInsets.bottom > 0) closedSince = DateTime.now();
    }
  }

  /// Add admins or moderators, pick the member, then [role] in the role
  /// picker, which preselects Moderator.
  Future<void> addWithRolePicker(String matrixId, String role) async {
    await $(AssignRolesView).$(_l10n.addAdminsOrModerators).tap();
    await $.waitUntilVisible($(AssignRolesMemberPickerView));
    final row = _row(AssignRolesMemberPickerView, matrixId);
    await $.waitUntilVisible(row, timeout: _serverTimeout);
    await row.tap();
    await $(AssignRolesMemberPickerView).$(_l10n.next).tap();
    await $.waitUntilVisible($(AssignRolesRolePickerView));
    await $(AssignRolesRolePickerView).$(role).tap();
    await $(AssignRolesRolePickerView).$(_l10n.done).tap();
    await $.waitUntilVisible($(AssignRolesView), timeout: _serverTimeout);
  }

  /// Swipes the member's row on Assign roles and taps [action].
  Future<void> _swipeAndTap(String matrixId, String action) async {
    final row = _row(AssignRolesView, matrixId);
    await $.waitUntilVisible(row, timeout: _serverTimeout);
    await $.tester.drag(row.first, const Offset(-300, 0));
    await $.pumpAndSettle();
    await $(AssignRolesView).$(action).tap();
  }

  Future<void> downgrade(String matrixId) =>
      _swipeAndTap(matrixId, _l10n.downgrade);

  Future<void> removeFromAssignRoles(String matrixId) =>
      _swipeAndTap(matrixId, _l10n.remove);
}
