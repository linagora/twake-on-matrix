import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/delete_group/repositories/delete_group_repository_impl.provider.dart';
import 'package:twake_chat/domain/delete_group/repositories/delete_group_repository.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/delete_group/delete_group_option.dart';

import 'delete_group_option_test.mocks.dart';

@GenerateNiceMocks([MockSpec<DeleteGroupRepository>()])
void main() {
  const roomId = '!room:example.com';

  late MockDeleteGroupRepository repository;

  setUp(() => repository = MockDeleteGroupRepository());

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
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          home: const Scaffold(
            body: DeleteGroupOption(roomId: roomId, groupName: 'Team'),
          ),
        ),
      ),
    );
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
}
