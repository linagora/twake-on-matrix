import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/app_state/search/search_state.dart';
import 'package:twake_chat/domain/contact/entities/contact_source_kind.dart';
import 'package:twake_chat/domain/contact/entities/contact_source_value.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/domain/direct_chat/entities/gone_direct_chats.dart';
import 'package:twake_chat/domain/direct_chat/usecases/get_gone_direct_chats_usecase.dart';
import 'package:twake_chat/domain/direct_chat/usecases/get_gone_direct_chats_usecase.provider.dart';
import 'package:twake_chat/domain/model/search/recent_chat_model.dart';
import 'package:twake_chat/domain/usecase/search/search_recent_chat_interactor.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_controller.dart';
import 'package:twake_chat/presentation/mixins/contacts_view_controller_mixin.dart';
import 'package:twake_chat/presentation/model/contact/get_presentation_contacts_success.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';

import '../fake_client.dart';

const _gone = '@erin:server';
const _live = '@bob:server';
const _recent = '@carol:server';

class _Screen with ContactsViewControllerMixin {}

class _Recents extends SearchRecentChatInteractor {
  @override
  Stream<Either<Failure, Success>> execute({
    required List<Room> rooms,
    required MatrixLocalizations matrixLocalizations,
    required String keyword,
    String? savedMessagesName,
    int? limit,
  }) => Stream.value(
    Right(
      SearchRecentChatSuccess(
        keyword: keyword,
        data: const [
          RecentChatSearchModel(
            '!gone:server',
            displayName: 'Discussion with Erin',
            directChatMatrixID: _gone,
          ),
          RecentChatSearchModel(
            '!live:server',
            displayName: 'Carol',
            directChatMatrixID: _recent,
          ),
        ],
      ),
    ),
  );
}

class _Contacts extends ContactsController {
  @override
  Stream<List<UnifiedContact>> build() => Stream.value(const [
    UnifiedContact(
      matrixId: _gone,
      canonicalDisplayName: 'Erin',
      sources: [ContactSourceValue(kind: ContactSourceKind.tomAddressBook)],
    ),
    UnifiedContact(
      matrixId: _live,
      canonicalDisplayName: 'Bob',
      sources: [ContactSourceValue(kind: ContactSourceKind.tomAddressBook)],
    ),
  ]);
}

class _GoneDirectChats extends Fake implements GetGoneDirectChatsUseCase {
  _GoneDirectChats(this.gone);

  final GoneDirectChats gone;

  @override
  GoneDirectChats execute() => gone;
}

void main() {
  late _Screen screen;

  setUp(() {
    getIt.registerSingleton<SearchRecentChatInteractor>(_Recents());
    screen = _Screen();
  });

  tearDown(() async {
    screen.disposeContactsMixin();
    await getIt.reset();
  });

  Future<void> refresh(
    WidgetTester tester, {
    required GoneDirectChats gone,
  }) async {
    late BuildContext context;
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          contactsControllerProvider.overrideWith(_Contacts.new),
          getGoneDirectChatsUseCaseProvider.overrideWithValue(
            _GoneDirectChats(gone),
          ),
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
    await tester.pump();
    await tester.pump();
    screen.refreshAllContacts(
      context: context,
      client: Client('c', database: EventIdListDatabase(const [])),
      matrixLocalizations: const MatrixDefaultLocalizations(),
    );
    await tester.pump();
  }

  List<String?> listedContacts(_Screen screen) =>
      screen.presentationContactNotifier.value.fold(
        (_) => const <String?>[],
        (success) =>
            success is GetPresentationContactsSuccess<PresentationContact>
            ? success.contacts.map((contact) => contact.matrixId).toList()
            : const <String?>[],
      );

  List<String?> listedRecents(_Screen screen) => screen
      .presentationRecentContactNotifier
      .value
      .map((recent) => recent.directChatMatrixID)
      .toList();

  testWidgets('a gone person is absent from the address book contacts', (
    tester,
  ) async {
    await refresh(
      tester,
      gone: const GoneDirectChats(peerIds: {_gone}, roomIds: {'!gone:server'}),
    );

    expect(listedContacts(screen), [_live]);
  });

  testWidgets('a gone person is absent from the recent suggestions', (
    tester,
  ) async {
    await refresh(
      tester,
      gone: const GoneDirectChats(peerIds: {_gone}, roomIds: {'!gone:server'}),
    );

    expect(listedRecents(screen), [_recent]);
  });

  testWidgets('a person with a live direct chat stays listed', (tester) async {
    await refresh(
      tester,
      gone: const GoneDirectChats(roomIds: {'!gone:server'}),
    );

    expect(listedContacts(screen), [_gone, _live]);
  });

  testWidgets('the left chat of a person still reachable is no suggestion', (
    tester,
  ) async {
    await refresh(
      tester,
      gone: const GoneDirectChats(roomIds: {'!gone:server'}),
    );

    expect(listedRecents(screen), [_recent]);
  });
}
