import 'package:dartz/dartz.dart' show Either;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/domain/usecase/room/set_permission_level_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

const readOnlyMemberId = '@charlie:example.com';

class _FakeClient extends Fake implements Client {
  @override
  final onSync = CachedStreamController<SyncUpdate>();

  @override
  bool get formatLocalpart => true;

  @override
  bool get mxidLocalPartFallback => true;
}

/// A group owned by the current user, with one read-only member.
class FakeGroup extends Fake implements Room {
  @override
  String get id => '!group:example.com';

  @override
  final Client client = _FakeClient();

  @override
  PowerLevel get ownPowerLevel => PowerLevel(100);

  @override
  PowerLevel getPowerLevelByUserId(String userId) => PowerLevel(0);

  @override
  StrippedStateEvent? getState(String typeKey, [String stateKey = '']) => null;

  late final readOnlyMember = User(
    readOnlyMemberId,
    membership: Membership.join.name,
    displayName: 'Charlie',
    room: this,
  );

  @override
  List<User> getParticipants([
    List<Membership> membershipFilter = const [
      Membership.join,
      Membership.invite,
      Membership.knock,
    ],
  ]) => [readOnlyMember];
}

class FakePermissionLevelInteractor extends Fake
    implements SetPermissionLevelInteractor {
  final levels = <int>[];

  @override
  Stream<Either<Failure, Success>> execute({
    required Room room,
    required Map<User, int> userPermissionLevels,
  }) {
    levels.addAll(userPermissionLevels.values);
    return const Stream.empty();
  }
}

Future<void> pumpGroupPage(WidgetTester tester, Widget page) async {
  await tester.pumpWidget(
    ProviderScope(
      child: Builder(
        builder: (context) => MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          theme: TwakeThemes.buildTheme(context, Brightness.light, null),
          home: page,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
