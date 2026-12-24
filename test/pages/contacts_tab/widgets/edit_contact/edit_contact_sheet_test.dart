import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/contact/phonebook/address_book_broadcaster.dart';
import 'package:twake_chat/data/contact/repositories/personal_contact_repository_impl.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/contacts_tab/providers/contacts_providers.dart';
import 'package:twake_chat/pages/contacts_tab/providers/edit_contact_controller.dart';
import 'package:twake_chat/pages/contacts_tab/providers/unified_contact_read_providers.dart';
import 'package:twake_chat/pages/contacts_tab/states/edit_contact_state.dart';
import 'package:twake_chat/pages/contacts_tab/widgets/edit_contact/edit_contact_action.dart';

import '../../../../domain/contact/fakes/build_contact_sync_service.dart';
import '../../../../domain/contact/fakes/fake_personal_contact_repository.dart';
import '../../../../domain/contact/fakes/fake_unified_contact_repository.dart';

class _Broadcaster extends AddressBookBroadcaster {
  _Broadcaster() : super(_noClient);

  static Null _noClient() => null;

  int notifications = 0;

  @override
  AddressBookBroadcaster pinnedToActiveAccount() => this;

  @override
  Future<void> notifyOtherDevices() async => notifications++;
}

final class _EditStates extends ProviderObserver {
  final states = <Object?>[];
  bool disposed = false;

  @override
  void didUpdateProvider(
    ProviderObserverContext context,
    Object? previousValue,
    Object? newValue,
  ) {
    if (context.provider is EditContactControllerProvider) states.add(newValue);
  }

  @override
  void didDisposeProvider(ProviderObserverContext context) {
    if (context.provider is EditContactControllerProvider) disposed = true;
  }
}

void main() {
  const userId = '@me:server';
  late FakePersonalContactRepository repository;
  late FakeUnifiedContactRepository store;
  late _Broadcaster broadcaster;
  late _EditStates editStates;

  setUp(() {
    repository = FakePersonalContactRepository(bobContact);
    store = FakeUnifiedContactRepository();
    broadcaster = _Broadcaster();
    editStates = _EditStates();
  });

  tearDown(() => store.dispose());

  Future<void> pump(
    WidgetTester tester, {
    String matrixId = '@bob:server',
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        observers: [editStates],
        overrides: [
          currentUserIdProvider.overrideWithValue(userId),
          unifiedContactProvider(matrixId).overrideWithValue(null),
          personalContactRepositoryProvider.overrideWithValue(repository),
          addressBookBroadcasterProvider.overrideWithValue(broadcaster),
          contactSyncServiceProvider(userId).overrideWithValue(
            buildContactSyncService(userId: userId, repository: store),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            appBar: AppBar(actions: [EditContactAction(matrixId: matrixId)]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openSheet(WidgetTester tester) async {
    await pump(tester);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
  }

  Finder nameField() => find.byType(TextField).first;

  TextField field(WidgetTester tester, Finder finder) =>
      tester.widget<TextField>(finder);

  testWidgets('offers no edit action for an unsaved person', (tester) async {
    await pump(tester, matrixId: '@carol:server');

    expect(find.text('Edit'), findsNothing);
  });

  testWidgets('offers no edit action on the own profile', (tester) async {
    repository.contact = bobContact.copyWith(matrixId: userId);

    await pump(tester, matrixId: userId);

    expect(find.text('Edit'), findsNothing);
  });

  testWidgets('prefills the saved name and a read-only Matrix ID', (
    tester,
  ) async {
    await openSheet(tester);

    expect(field(tester, nameField()).controller?.text, 'Bob Old');
    final matrixId = field(tester, find.byType(TextField).last);
    expect(matrixId.controller?.text, '@bob:server');
    expect(matrixId.readOnly, isTrue);
  });

  testWidgets('saves the trimmed name, closes and notifies the devices', (
    tester,
  ) async {
    await openSheet(tester);

    await tester.enterText(nameField(), '  Robert ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repository.renames, ['Robert']);
    expect(broadcaster.notifications, 1);
    expect(find.text('Edit contact'), findsNothing);
  });

  testWidgets('closes without a write when the name is unchanged', (
    tester,
  ) async {
    await openSheet(tester);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repository.renames, isEmpty);
    expect(broadcaster.notifications, 0);
    expect(find.text('Edit contact'), findsNothing);
  });

  testWidgets('cancel discards the input', (tester) async {
    await openSheet(tester);

    await tester.enterText(nameField(), 'Robert');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(repository.renames, isEmpty);
    expect(find.text('Edit contact'), findsNothing);
  });

  testWidgets('system back discards the input', (tester) async {
    await openSheet(tester);

    await tester.enterText(nameField(), 'Robert');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(repository.renames, isEmpty);
    expect(find.text('Edit contact'), findsNothing);
  });

  testWidgets('rejects a blank name', (tester) async {
    await openSheet(tester);

    await tester.enterText(nameField(), '   ');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a name'), findsOneWidget);
    expect(repository.renames, isEmpty);
  });

  testWidgets('stops the input at 100 characters', (tester) async {
    await openSheet(tester);

    await tester.enterText(nameField(), 'a' * 120);

    expect(field(tester, nameField()).controller?.text, 'a' * 100);
  });

  testWidgets('submits once while saving', (tester) async {
    repository.gate = Completer<void>();
    await openSheet(tester);
    await tester.enterText(nameField(), 'Robert');

    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(repository.renames, ['Robert']);
    repository.gate!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('a sheet closed while saving finishes the save quietly', (
    tester,
  ) async {
    repository.gate = Completer<void>();
    await openSheet(tester);
    await tester.enterText(nameField(), 'Robert');

    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Edit contact'), findsNothing);

    repository.gate!.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(repository.renames, ['Robert']);
    expect(broadcaster.notifications, 1);
    expect(find.byType(Scaffold), findsOneWidget);
  });

  testWidgets('a sheet closed while a save fails ends the save quietly', (
    tester,
  ) async {
    repository
      ..gate = Completer<void>()
      ..fails = true;
    await openSheet(tester);
    await tester.enterText(nameField(), 'Robert');

    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    repository.gate!.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Edit'), findsOneWidget);
    expect(store.store, isEmpty);
    expect(broadcaster.notifications, 0);
    expect(editStates.states.last, isA<EditContactFailed>());
    expect(editStates.disposed, isTrue);
  });

  testWidgets('keeps the input on failure and allows a retry', (tester) async {
    repository.fails = true;
    await openSheet(tester);
    await tester.enterText(nameField(), 'Robert');

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      find.text('The name could not be saved. Try again.'),
      findsOneWidget,
    );
    expect(field(tester, nameField()).controller?.text, 'Robert');
    expect(broadcaster.notifications, 0);

    repository.fails = false;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repository.renames, ['Robert', 'Robert']);
    expect(find.text('Edit contact'), findsNothing);
  });
}
