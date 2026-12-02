import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/data/room_members/repositories/room_members_repository_impl.provider.dart';
import 'package:twake_chat/domain/room_members/exceptions/room_members_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/removed/removed.dart';
import 'package:twake_chat/pages/chat_details/room_members_controller.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import '../fake_room_members_repository.dart';
import 'removed_room_members_listener_test.mocks.dart';

const _roomId = '!group:example.com';
const _alice = '@alice:example.com';

MockRoom _group() {
  final room = MockRoom();
  when(room.id).thenReturn(_roomId);
  when(room.getParticipants(any)).thenAnswer((_) => []);
  return room;
}

Future<RoomMembersController> _pumpRemoved(
  WidgetTester tester,
  FakeRoomMembersRepository repository,
) async {
  final navigatorKey = TwakeApp.routerKey = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [roomMembersRepositoryProvider.overrideWithValue(repository)],
      child: Builder(
        builder: (context) => MaterialApp(
          navigatorKey: navigatorKey,
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          theme: TwakeThemes.buildTheme(context, Brightness.light, null),
          home: const Scaffold(body: Text('Group info')),
        ),
      ),
    ),
  );
  navigatorKey.currentState!.push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(body: Removed(room: _group())),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(
    tester.element(find.byType(Removed)),
  ).read(roomMembersControllerProvider(_roomId).notifier);
}

Future<void> _settleDialog(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 1));

@GenerateNiceMocks([MockSpec<Room>()])
void main() {
  late FakeRoomMembersRepository repository;

  setUp(() {
    PlatformInfos.isTestingForIOS = true;
    GetIt.instance.registerSingleton(ResponsiveUtils());
    repository = FakeRoomMembersRepository();
  });

  tearDown(() {
    GetIt.instance.reset();
    PlatformInfos.isTestingForIOS = false;
  });

  testWidgets('an unban shows the loading dialog, then its error', (
    tester,
  ) async {
    final controller = await _pumpRemoved(tester, repository);

    final unban = controller.unban(_alice);
    await _settleDialog(tester);
    expect(find.byType(ProgressDialog), findsOneWidget);

    repository.pending.completeError(
      const RoomMembersPermissionDeniedException(),
    );
    await unban;
    await _settleDialog(tester);

    expect(find.byType(ProgressDialog), findsNothing);
    expect(
      find.text(
        L10n.of(tester.element(find.byType(Removed)))!.permissionErrorUnbanUser,
      ),
      findsOneWidget,
    );
  });

  testWidgets('unbanning the last removed member closes the page', (
    tester,
  ) async {
    final controller = await _pumpRemoved(tester, repository);

    final unban = controller.unban(_alice);
    await _settleDialog(tester);
    repository.pending.complete();
    await unban;
    await tester.pumpAndSettle();

    expect(find.byType(ProgressDialog), findsNothing);
    expect(find.byType(Removed), findsNothing);
    expect(find.text('Group info'), findsOneWidget);
  });

  testWidgets('a role change is left to Group info', (tester) async {
    final controller = await _pumpRemoved(tester, repository);

    final change = controller.changeRole(userId: _alice, powerLevel: 80);
    await _settleDialog(tester);
    expect(find.byType(ProgressDialog), findsNothing);

    repository.pending.complete();
    await change;
    await tester.pumpAndSettle();

    expect(find.byType(Removed), findsOneWidget);
  });
}
