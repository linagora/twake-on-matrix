import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/app_state/contact/get_contacts_state.dart';
import 'package:twake_chat/domain/app_state/contact/get_phonebook_contact_state.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/domain/usecase/search/search_recent_chat_interactor.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_controller.dart';
import 'package:twake_chat/presentation/mixins/contacts_view_controller_mixin.dart';
import 'package:twake_chat/presentation/model/contact/get_presentation_contacts_empty.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

import '../fake_client.dart';

// Need: while the contact store is loading with no value, the recent chats
// still refresh (they come from the rooms, not from the store), but the
// contact lists must not publish an empty result (it would be a fake "no
// contacts"). A store that failed before its first value shows the empty
// state, not the loader.

class _RecentSearchCounter extends SearchRecentChatInteractor {
  int calls = 0;

  @override
  Stream<Either<Failure, Success>> execute({
    required List<Room> rooms,
    required MatrixLocalizations matrixLocalizations,
    required String keyword,
    String? savedMessagesName,
    int? limit,
  }) {
    calls++;
    return super.execute(
      rooms: rooms,
      matrixLocalizations: matrixLocalizations,
      keyword: keyword,
      savedMessagesName: savedMessagesName,
      limit: limit,
    );
  }
}

class _Screen with ContactsViewControllerMixin {}

class _StoreStream extends ContactsController {
  _StoreStream(this._stream);

  final Stream<List<UnifiedContact>> _stream;

  @override
  Stream<List<UnifiedContact>> build() => _stream;
}

class _Harness {
  final recents = _RecentSearchCounter();
  late final _Screen screen;

  /// The mixin refreshes everything once, with the store as [stream] says.
  Future<void> refresh(
    WidgetTester tester,
    Stream<List<UnifiedContact>> stream,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          contactsControllerProvider.overrideWith(() => _StoreStream(stream)),
          activeMatrixClientProvider.overrideWithValue(null),
        ],
        child: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    ProviderScope.containerOf(
      context,
    ).listen(contactsControllerProvider, (_, _) {});
    // One frame lets the stream deliver its first event (value or error).
    await tester.pump();
    await tester.pump();
    screen.refreshAllContacts(
      context: context,
      client: Client('c', database: EventIdListDatabase(const [])),
      matrixLocalizations: const MatrixDefaultLocalizations(),
    );
    await tester.pump();
  }
}

void main() {
  late _Harness harness;

  setUp(() {
    harness = _Harness();
    getIt.registerSingleton<SearchRecentChatInteractor>(harness.recents);
    harness.screen = _Screen();
  });

  tearDown(() async {
    harness.screen.disposeContactsMixin();
    await getIt.reset();
  });

  group('Contact store loading with no value yet', () {
    testWidgets('the recent chats still refresh', (tester) async {
      final loading = StreamController<List<UnifiedContact>>();
      addTearDown(loading.close);
      await harness.refresh(tester, loading.stream);

      expect(harness.recents.calls, 1);
    });

    testWidgets('the contact list publishes no empty result', (tester) async {
      final loading = StreamController<List<UnifiedContact>>();
      addTearDown(loading.close);
      await harness.refresh(tester, loading.stream);

      final state = harness.screen.presentationContactNotifier.value;
      expect(state, const Right<Failure, Success>(ContactsInitial()));
      expect(harness.screen.isWaitingContacts, isTrue);
    });

    testWidgets('the phonebook list publishes no empty result', (tester) async {
      final loading = StreamController<List<UnifiedContact>>();
      addTearDown(loading.close);
      await harness.refresh(tester, loading.stream);

      expect(
        harness.screen.presentationPhonebookContactNotifier.value,
        const Right<Failure, Success>(GetPhonebookContactsInitial()),
      );
    });
  });

  group('Contact store failed before its first value', () {
    testWidgets('the contacts show the empty state, not the loader', (
      tester,
    ) async {
      await harness.refresh(
        tester,
        Stream<List<UnifiedContact>>.error(Exception('offline')),
      );

      final state = harness.screen.presentationContactNotifier.value;
      expect(state.isLeft(), isTrue);
      state.fold(
        (failure) => expect(failure, isA<GetPresentationContactsEmpty>()),
        (_) => fail('expected the empty state'),
      );
      expect(harness.screen.isWaitingContacts, isFalse);
    });
  });
}
