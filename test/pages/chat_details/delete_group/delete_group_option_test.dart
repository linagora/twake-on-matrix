import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/data/delete_group/repositories/delete_group_repository_impl.provider.dart';
import 'package:twake_chat/domain/delete_group/exceptions/delete_group_exception.dart';
import 'package:twake_chat/domain/delete_group/repositories/delete_group_repository.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/delete_group/delete_group_option.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import 'delete_group_option_test.mocks.dart';

@GenerateNiceMocks([MockSpec<DeleteGroupRepository>()])
void main() {
  const roomId = '!room:example.com';

  late MockDeleteGroupRepository repository;

  const bob = '@bob:example.com';

  setUp(() {
    getIt.registerSingleton(ResponsiveUtils());
    repository = MockDeleteGroupRepository();
    when(repository.canDelete(roomId)).thenReturn(true);
    when(repository.fetchOtherMemberIds(roomId)).thenAnswer((_) async => [bob]);
  });

  tearDown(() => getIt.reset());

  Future<void> pumpOption(
    WidgetTester tester, {
    required bool canDelete,
  }) async {
    when(
      repository.watchCanDelete(roomId),
    ).thenAnswer((_) => Stream.value(canDelete));
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [deleteGroupRepositoryProvider.overrideWithValue(repository)],
    );
    final router = GoRouter(
      navigatorKey: TwakeApp.routerKey = GlobalKey<NavigatorState>(),
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: DeleteGroupOption(roomId: roomId, groupName: 'Team'),
          ),
        ),
        GoRoute(path: '/rooms', builder: (_, _) => const Text('Chat list')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> confirmDelete(WidgetTester tester) async {
    await tester.tap(find.text('Delete group'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
  }

  testWidgets('build_whenTheUserMayNotDelete_showsNothing', (tester) async {
    // Act
    await pumpOption(tester, canDelete: false);

    // Assert
    expect(find.text('Delete group'), findsNothing);
  });

  testWidgets('build_whenTheUserMayDelete_showsTheRow', (tester) async {
    // Act
    await pumpOption(tester, canDelete: true);

    // Assert
    expect(find.text('Delete group'), findsOneWidget);
  });

  testWidgets('tap_asksForConfirmation', (tester) async {
    // Arrange
    await pumpOption(tester, canDelete: true);

    // Act
    await tester.tap(find.text('Delete group'));
    await tester.pumpAndSettle();

    // Assert
    expect(find.text('Delete this group?'), findsOneWidget);
    expect(
      find.text(
        'Everyone is removed from Team and the group disappears from your '
        'chats. This cannot be undone.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('cancel_deletesNothing', (tester) async {
    // Arrange
    await pumpOption(tester, canDelete: true);
    await tester.tap(find.text('Delete group'));
    await tester.pumpAndSettle();

    // Act
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Assert
    expect(find.text('Delete this group?'), findsNothing);
    verifyNever(repository.close(any));
  });

  testWidgets('confirm_whenDeleted_goesToTheChatList', (tester) async {
    // Arrange
    await pumpOption(tester, canDelete: true);

    // Act
    await confirmDelete(tester);

    // Assert
    verify(repository.kick(roomId: roomId, userId: bob)).called(1);
    verify(repository.leaveAndForget(roomId)).called(1);
    expect(find.text('Chat list'), findsOneWidget);
  });

  testWidgets('back_whileDeleting_keepsTheLoadingDialog', (tester) async {
    // Arrange
    final kick = Completer<void>();
    when(
      repository.kick(roomId: roomId, userId: bob),
    ).thenAnswer((_) => kick.future);
    await pumpOption(tester, canDelete: true);
    await tester.tap(find.text('Delete group'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pump();

    // Act
    await tester.binding.handlePopRoute();
    await tester.pump();

    // Assert
    expect(find.byType(ProgressDialog), findsOneWidget);
    kick.complete();
    await tester.pumpAndSettle();
    verify(repository.leaveAndForget(roomId)).called(1);
    expect(find.text('Chat list'), findsOneWidget);
  });

  testWidgets('confirm_showsWhichMemberIsBeingRemoved', (tester) async {
    // Arrange
    final kick = Completer<void>();
    when(
      repository.kick(roomId: roomId, userId: bob),
    ).thenAnswer((_) => kick.future);
    await pumpOption(tester, canDelete: true);
    await tester.tap(find.text('Delete group'));
    await tester.pumpAndSettle();

    // Act
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump();

    // Assert
    expect(find.text('Removing member 1 of 1'), findsOneWidget);
    kick.complete();
    await tester.pumpAndSettle();
    expect(find.text('Chat list'), findsOneWidget);
  });

  testWidgets('confirm_whenAMemberStays_saysToTryAgain', (tester) async {
    // Arrange
    when(
      repository.kick(roomId: roomId, userId: bob),
    ).thenThrow(const DeleteGroupFailedException('boom'));
    await pumpOption(tester, canDelete: true);

    // Act
    await confirmDelete(tester);

    // Assert
    expect(find.text('Some members could not be removed.'), findsOneWidget);
    verifyNever(repository.leaveAndForget(roomId));
  });

  testWidgets('retry_afterAMemberStayed_resumesWithoutAskingAgain', (
    tester,
  ) async {
    // Arrange
    var kicks = 0;
    when(repository.kick(roomId: roomId, userId: bob)).thenAnswer((_) async {
      if (kicks++ == 0) throw const DeleteGroupFailedException('boom');
    });
    await pumpOption(tester, canDelete: true);
    await confirmDelete(tester);

    // Act
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    // Assert
    expect(find.text('Delete this group?'), findsNothing);
    verify(repository.kick(roomId: roomId, userId: bob)).called(2);
    verify(repository.leaveAndForget(roomId)).called(1);
    expect(find.text('Chat list'), findsOneWidget);
  });

  testWidgets('confirm_whenClosingFails_saysItFailed', (tester) async {
    // Arrange
    when(
      repository.close(roomId),
    ).thenThrow(const DeleteGroupPermissionDeniedException());
    await pumpOption(tester, canDelete: true);

    // Act
    await confirmDelete(tester);

    // Assert
    expect(find.text('Failed to delete the group.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    verifyNever(repository.kick(roomId: roomId, userId: bob));
  });
}
