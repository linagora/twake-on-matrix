import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_with_timestamp_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:pull_down_button/pull_down_button.dart';
import '../base/core_robot.dart';

/// Robot for interacting with message context menu dialog
class MessageContextMenuRobot extends CoreRobot {
  MessageContextMenuRobot(super.$);

  /// Find SafeArea widget in the dialog
  PatrolFinder getSafeArea() {
    return $(MessageContentWithTimestampBuilder.dialogSafeAreaKey);
  }

  /// Find the SingleChildScrollView of the message preview in the dialog
  PatrolFinder getDialogScrollView() {
    return $(
      find.descendant(
        of: find.byKey(const ValueKey('MessagePreviewBubbleClip')),
        matching: find.byType(SingleChildScrollView),
      ),
    );
  }

  /// Find the backdrop filter (background)
  PatrolFinder getBackdrop() {
    return $(BackdropFilter);
  }

  /// Find the PullDownMenu (context menu items)
  PatrolFinder getContextMenu() {
    return $(PullDownMenu);
  }

  /// Get BuildContext from the context menu
  BuildContext _getContext() {
    return $.tester.element(getContextMenu().finder);
  }

  /// Find a specific menu item by text
  PatrolFinder getMenuItem(String text) {
    return $(
      find.descendant(of: getContextMenu().finder, matching: find.text(text)),
    );
  }

  /// Get Reply menu item
  PatrolFinder getReplyItem() {
    final context = _getContext();
    return getMenuItem(L10n.of(context)!.reply);
  }

  /// Get Forward menu item
  PatrolFinder getForwardItem() {
    final context = _getContext();
    return getMenuItem(L10n.of(context)!.forward);
  }

  /// Get Copy menu item
  PatrolFinder getCopyItem() {
    final context = _getContext();
    return getMenuItem(L10n.of(context)!.copy);
  }

  /// Get Pin menu item
  PatrolFinder getPinItem({required bool isPinned}) {
    final context = _getContext();
    return getMenuItem(
      isPinned ? L10n.of(context)!.unpin : L10n.of(context)!.pin,
    );
  }

  /// Get Select menu item
  PatrolFinder getSelectItem() {
    final context = _getContext();
    return getMenuItem(L10n.of(context)!.select);
  }

  /// Verify SafeArea wraps SingleChildScrollView
  Future<void> verifySafeAreaHierarchy() async {
    // Find SafeArea
    expect(getSafeArea().exists, isTrue, reason: 'SafeArea not found');

    // Find SingleChildScrollView inside SafeArea
    final scrollViewInSafeArea = find.descendant(
      of: getSafeArea().finder,
      matching: getDialogScrollView().finder,
    );

    expect(
      scrollViewInSafeArea,
      findsAtLeastNWidgets(1),
      reason: 'SingleChildScrollView not inside SafeArea',
    );
  }

  /// Verify ClampingScrollPhysics is used
  Future<void> verifyClampingScrollPhysics() async {
    // Find SingleChildScrollView inside SafeArea (to get the specific one in dialog)
    final scrollViewInSafeArea = find.descendant(
      of: getSafeArea().finder,
      matching: getDialogScrollView().finder,
    );

    final scrollViews = $.tester.widgetList<SingleChildScrollView>(
      scrollViewInSafeArea,
    );

    // Find the first one (should be our dialog's scroll view)
    final dialogScrollView = scrollViews.first;

    expect(
      dialogScrollView.physics,
      isA<ClampingScrollPhysics>(),
      reason: 'Should use ClampingScrollPhysics',
    );
  }

  /// Scroll to the top of the message preview
  Future<void> scrollDialogToTop() async {
    // Find SingleChildScrollView inside SafeArea (the dialog's scroll view)
    final scrollViewInSafeArea = find.descendant(
      of: getSafeArea().finder,
      matching: getDialogScrollView().finder,
    );

    // Scroll all the way to the top
    await $.tester.drag(scrollViewInSafeArea.first, const Offset(0, 5000));
    await $.pumpAndSettle();
  }

  /// Scroll to the bottom of the message preview
  Future<void> scrollDialogToBottom() async {
    // Find SingleChildScrollView inside SafeArea (the dialog's scroll view)
    final scrollViewInSafeArea = find.descendant(
      of: getSafeArea().finder,
      matching: getDialogScrollView().finder,
    );

    // Scroll all the way to the bottom
    await $.tester.drag(scrollViewInSafeArea.first, const Offset(0, -5000));
    await $.pumpAndSettle();
  }

  /// Close the dialog by tapping backdrop
  Future<void> closeByTappingBackdrop() async {
    // Tap at top-left corner of screen (outside the dialog)
    // This is more reliable than trying to find the GestureDetector
    await $.tester.tapAt(const Offset(10, 10));
    // Use pump() with a specific duration instead of pumpAndSettle()
    // to avoid potential timeout issues with continuous animations
    await $.pump(const Duration(milliseconds: 300));
    await $.pump();
  }

  /// Verify SafeArea respects insets
  Future<void> verifySafeAreaInsets() async {
    // With a keyed finder, there is exactly one match — the dialog SafeArea
    final safeArea = $.tester.widget<SafeArea>(getSafeArea().finder);
    expect(safeArea.top, isTrue, reason: 'Top inset not respected');
    expect(safeArea.bottom, isTrue, reason: 'Bottom inset not respected');
    expect(safeArea.left, isTrue, reason: 'Left inset not respected');
    expect(safeArea.right, isTrue, reason: 'Right inset not respected');
  }

  /// Wait for dialog to appear
  Future<void> waitForDialogToAppear() async {
    await $.waitUntilVisible(
      getSafeArea(),
      timeout: const Duration(seconds: 5),
    );
  }
}
