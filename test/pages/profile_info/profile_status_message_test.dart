import 'dart:async';

import 'package:dartz/dartz.dart' hide State;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/domain/app_state/user_info/get_user_info_state.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';
import 'package:twake_chat/domain/usecase/user_info/get_user_info_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_details.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_controller.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/profile_info_body.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/profile_status_message.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/providers/person_presence_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

const _bob = '@bob:example.com';

const _longStatus =
    'Away at the conference all week, back on Monday. For anything urgent '
    'please call the office, someone from the team will answer.';

class _FakeGetUserInfoInteractor extends Fake implements GetUserInfoInteractor {
  @override
  Stream<Either<Failure, Success>> execute({String? userId}) =>
      const Stream.empty();
}

class _NoContacts extends ContactsController {
  @override
  Stream<List<UnifiedContact>> build() => Stream.value(const []);
}

class _FakeClient extends Fake implements Client {
  @override
  String get userID => '@me:example.com';
}

class _FakeRoom extends Fake implements Room {
  @override
  final Client client = _FakeClient();

  @override
  PowerLevel get ownPowerLevel => PowerLevel(0);

  @override
  bool get canBan => false;

  @override
  String get id => '!room:example.com';

  @override
  StrippedStateEvent? getState(String typeKey, [String stateKey = '']) => null;
}

class _FakeUser extends Fake implements User {
  @override
  String get id => _bob;

  @override
  Membership get membership => Membership.join;

  @override
  final Room room = _FakeRoom();

  @override
  PowerLevel get powerLevel => PowerLevel(0);

  @override
  bool get canBan => false;

  @override
  Uri? get avatarUrl => null;

  @override
  String calcDisplayname({
    bool? formatLocalpart,
    bool? mxidLocalPartFallback,
    MatrixLocalizations i18n = const MatrixDefaultLocalizations(),
  }) => 'Bob';
}

void main() {
  setUp(() {
    GetIt.instance.registerSingleton(ResponsiveUtils());
    GetIt.instance.registerSingleton<GetUserInfoInteractor>(
      _FakeGetUserInfoInteractor(),
    );
  });

  tearDown(GetIt.instance.reset);

  Widget contactInfo(String? matrixId) => ChatProfileInfoDetails(
    matrixId: matrixId,
    userInfoNotifier: ValueNotifier<Either<Failure, Success>>(
      Right(GettingUserInfo()),
    ),
    isBlockedUserNotifier: ValueNotifier(false),
    blockUserLoadingNotifier: ValueNotifier(null),
  );

  Stream<PersonPresence?> online({String? status}) => Stream.value(
    PersonPresence(status: PresenceStatus.online, statusMessage: status),
  );

  Future<void> pumpOnPhone(
    WidgetTester tester,
    Widget child, {
    required Stream<PersonPresence?> presence,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: ProviderContainer.test(
          retry: (_, _) => null,
          overrides: [
            matrixClientProvider.overrideWithValue(_FakeClient()),
            contactsControllerProvider.overrideWith(_NoContacts.new),
            personPresenceProvider(_bob).overrideWith((ref) => presence),
          ],
        ),
        child: MaterialApp(
          locale: const Locale('en'),
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  void expectWholeStatus(WidgetTester tester) {
    final status = find.descendant(
      of: find.byType(ProfileStatusMessage),
      matching: find.text(_longStatus),
    );
    expect(status, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(status);
    expect(paragraph.maxLines, isNull);
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(
      paragraph.size.height,
      greaterThan(paragraph.getMinIntrinsicHeight(double.infinity)),
    );
    expect(tester.takeException(), isNull);
  }

  testWidgets('a long status wraps in full in the member profile', (
    tester,
  ) async {
    await pumpOnPhone(
      tester,
      ProfileInfoBody(user: _FakeUser()),
      presence: online(status: _longStatus),
    );

    expectWholeStatus(tester);
  });

  testWidgets('a long status wraps in full in Contact info', (tester) async {
    await pumpOnPhone(
      tester,
      contactInfo(_bob),
      presence: online(status: _longStatus),
    );

    expectWholeStatus(tester);
  });

  for (final (state, presence) in [
    ('without a status', () => online()),
    ('while the presence loads', () => const Stream<PersonPresence?>.empty()),
    (
      'when the presence fails',
      () => Stream<PersonPresence?>.error(Exception('presence')),
    ),
  ]) {
    testWidgets('takes no space $state', (tester) async {
      await pumpOnPhone(tester, contactInfo(_bob), presence: presence());

      expect(tester.getSize(find.byType(ProfileStatusMessage)).height, 0);
    });
  }

  testWidgets('follows a status that changes and is then cleared', (
    tester,
  ) async {
    final presence = StreamController<PersonPresence?>();
    addTearDown(presence.close);
    Future<void> publish(String? status) async {
      presence.add(
        PersonPresence(status: PresenceStatus.online, statusMessage: status),
      );
      await tester.pump();
      await tester.pump();
    }

    await pumpOnPhone(tester, contactInfo(_bob), presence: presence.stream);
    await publish('In a meeting');
    expect(find.text('In a meeting'), findsOneWidget);

    await publish('Back at my desk');
    expect(find.text('In a meeting'), findsNothing);
    expect(find.text('Back at my desk'), findsOneWidget);

    await publish(null);
    expect(tester.getSize(find.byType(ProfileStatusMessage)).height, 0);
  });

  testWidgets('is absent for a contact without a Matrix ID', (tester) async {
    await pumpOnPhone(tester, contactInfo(null), presence: online());

    expect(find.byType(ProfileStatusMessage), findsNothing);
  });
}
