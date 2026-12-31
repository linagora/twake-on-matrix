import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/domain/app_state/user_info/get_user_info_state.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_details.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_controller.dart';

import '../../utils/accessible_name.dart';

class _NoContacts extends ContactsController {
  @override
  Stream<List<UnifiedContact>> build() => Stream.value(const []);
}

const _matrixId = '@bob:example.com';

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [contactsControllerProvider.overrideWith(_NoContacts.new)],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ChatProfileInfoDetails(
              matrixId: _matrixId,
              userInfoNotifier: ValueNotifier<Either<Failure, Success>>(
                Right(GettingUserInfo()),
              ),
              isBlockedUserNotifier: ValueNotifier(false),
              blockUserLoadingNotifier: ValueNotifier(null),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the copy action names the field it copies', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    final copy = byAccessibleName(RegExp('^Copy '));
    expect(copy, findsOneWidget);
    final node = copy.evaluate().single;
    expect(accessibleName(node).toLowerCase(), contains('username'));
    expect(isActivatableButton(node), isTrue);
    handle.dispose();
  });

  testWidgets('the copy action never reads out the value it copies', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    final name = accessibleName(
      byAccessibleName(RegExp('^Copy ')).evaluate().single,
    );
    expect(name, isNot(contains('bob')));
    expect(name, isNot(contains('example.com')));
    handle.dispose();
  });

  testWidgets('the copy action passes the labeled tap target guideline', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
