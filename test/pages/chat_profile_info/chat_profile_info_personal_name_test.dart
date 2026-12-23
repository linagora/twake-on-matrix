import 'package:dartz/dartz.dart' hide State;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/domain/app_state/user_info/get_user_info_state.dart';
import 'package:twake_chat/domain/model/user_info/user_info.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_app_bar_view.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_style.dart';
import 'package:twake_chat/pages/contacts_tab/providers/personal_contact_providers.dart';
import 'package:twake_chat/providers/person_presence_provider.dart';

import '../../domain/contact/fakes/fake_personal_contact_repository.dart';

void main() {
  Future<void> pump(WidgetTester tester, {required bool saved}) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final userInfo = ValueNotifier<Either<Failure, Success>>(
      Right(
        GetUserInfoSuccess(const UserInfo(displayName: 'Robert Directory')),
      ),
    );
    final isBlocked = ValueNotifier(false);
    final blockLoading = ValueNotifier<bool?>(null);
    final animation = AnimationController(
      vsync: tester,
      duration: const Duration(milliseconds: 100),
    );
    addTearDown(animation.dispose);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          personPresenceProvider(
            '@bob:server',
          ).overrideWith((ref) => const Stream.empty()),
          personalContactProvider(
            '@bob:server',
          ).overrideWith((ref) async => saved ? bobContact : null),
        ],
        child: MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ChatProfileInfoAppBarView(
                displayName: 'Robert Public',
                matrixId: '@bob:server',
                userInfoNotifier: userInfo,
                isBlockedUserNotifier: isBlocked,
                blockUserLoadingNotifier: blockLoading,
                groupInfoHeight: ChatProfileInfoStyle.toolbarHeightSliverAppBar,
                maxGroupInfoHeight: ChatProfileInfoStyle.maxAvatarHeight,
                onChatInfoTap: () {},
                animationController: animation,
                onMessage: () {},
                onSearch: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('shows the saved name over the public one', (tester) async {
    await pump(tester, saved: true);

    expect(find.textContaining('Bob Old'), findsWidgets);
    expect(find.textContaining('Robert Public'), findsNothing);
    expect(find.textContaining('Robert Directory'), findsNothing);
  });

  testWidgets('keeps the directory name of an unsaved person', (tester) async {
    await pump(tester, saved: false);

    expect(find.textContaining('Robert Directory'), findsWidgets);
  });
}
