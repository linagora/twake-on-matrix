import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/direct_chat/repositories/direct_chat_repository_impl.provider.dart';
import 'package:twake_chat/domain/direct_chat/exceptions/create_direct_chat_exception.dart';
import 'package:twake_chat/domain/direct_chat/repositories/direct_chat_repository.dart';
import 'package:twake_chat/pages/chat_draft/draft_chat_controller.dart';
import 'package:twake_chat/pages/chat_draft/states/draft_chat_room_result.dart';
import 'package:twake_chat/pages/chat_draft/states/draft_chat_state.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/report_failure_provider.dart';

const _bob = '@bob:s';
const _alice = '@alice:s';

class _FakeClient extends Fake implements Client {}

class _ActiveClient extends Notifier<Client?> {
  _ActiveClient(this.initial);

  final Client? initial;

  @override
  Client? build() => initial;

  // ignore: use_setters_to_change_properties
  void set(Client? client) => state = client;
}

class _GatedRepository extends Fake implements DirectChatRepository {
  final calls = <Completer<String>>[];
  final requestedFor = <String>[];
  var usable = true;

  @override
  Future<String> createDirectChat({required String contactMxId}) {
    requestedFor.add(contactMxId);
    final call = Completer<String>();
    calls.add(call);
    return call.future;
  }

  @override
  bool isUsableDirectChat({
    required String roomId,
    required String contactMxId,
  }) => usable;

  @override
  String? findDirectChat({required String contactMxId}) => null;
}

class _Draft {
  _Draft() {
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        activeMatrixClientProvider.overrideWith(
          (ref) => ref.watch(activeClient),
        ),
        directChatRepositoryProvider.overrideWithValue(repository),
        reportFailureProvider.overrideWithValue(
          (error, _, what) => reported.add((error, what)),
        ),
      ],
    );
    for (final contact in [_bob, _alice]) {
      subscriptions[contact] = container.listen(
        draftChatControllerProvider(contact),
        (_, _) {},
      );
    }
  }

  final repository = _GatedRepository();
  final reported = <(Object, String)>[];
  final subscriptions = <String, ProviderSubscription<DraftChatState>>{};
  final activeClient = NotifierProvider<_ActiveClient, Client?>(
    () => _ActiveClient(_FakeClient()),
  );
  late final ProviderContainer container;

  DraftChatController controller([String contact = _bob]) =>
      container.read(draftChatControllerProvider(contact).notifier);

  DraftChatState state([String contact = _bob]) =>
      container.read(draftChatControllerProvider(contact));

  Future<DraftChatRoomResult> createRoom([String contact = _bob]) =>
      controller(contact).createRoom();

  Completer<String> get lastCall => repository.calls.last;
}

Matcher _created(String roomId) =>
    isA<DraftChatRoomCreated>().having((r) => r.roomId, 'roomId', roomId);

void main() {
  test('a new draft is idle', () {
    final draft = _Draft();

    expect(draft.state(), const DraftChatState());
  });

  test('a created room is handed back and the draft is idle again', () async {
    final draft = _Draft();

    final result = draft.createRoom();
    expect(draft.state().isSending, isTrue);
    expect(draft.repository.requestedFor, [_bob]);
    draft.lastCall.complete('!r:s');

    expect(await result, _created('!r:s'));
    expect(draft.state().isSending, isFalse);
    expect(draft.reported, isEmpty);
  });

  group('a typed failure ends the send and is not reported', () {
    for (final failure in <Object>[
      const CreateDirectChatForbiddenException(),
      CreateDirectChatFailedException(StateError('offline')),
    ]) {
      test('${failure.runtimeType}', () async {
        final draft = _Draft();

        final result = draft.createRoom();
        draft.lastCall.completeError(failure);

        expect(await result, isA<DraftChatRoomFailed>());
        expect(draft.state().isSending, isFalse);
        expect(draft.reported, isEmpty);
      });
    }
  });

  group('an unexpected error ends the send and is reported', () {
    for (final failure in <Object>[
      StateError('No active Matrix client'),
      ArgumentError('boom'),
    ]) {
      test('${failure.runtimeType}', () async {
        final draft = _Draft();

        final result = draft.createRoom();
        draft.lastCall.completeError(failure);

        expect(await result, isA<DraftChatRoomFailed>());
        expect(draft.state().isSending, isFalse);
        expect(draft.reported, [(failure, 'DraftChatController::createRoom')]);
      });
    }
  });

  test(
    'a room that is not a usable chat with the contact is unusable',
    () async {
      final draft = _Draft();
      draft.repository.usable = false;

      final result = draft.createRoom();
      draft.lastCall.complete('!r:s');

      expect(await result, isA<DraftChatRoomUnusable>());
      expect(draft.state().isSending, isFalse);
    },
  );

  test('an account switched during the request is stale', () async {
    final draft = _Draft();

    final result = draft.createRoom();
    draft.container.read(draft.activeClient.notifier).set(_FakeClient());
    await draft.container.pump();
    draft.lastCall.complete('!r:s');

    expect(await result, isA<DraftChatRoomStale>());
    expect(draft.state().isSending, isFalse);
  });

  test(
    'a request made with no active account still hands back its room',
    () async {
      final draft = _Draft();
      draft.container.read(draft.activeClient.notifier).set(null);

      final result = draft.createRoom();
      draft.lastCall.complete('!r:s');

      expect(await result, _created('!r:s'));
    },
  );

  test('a second send during the first creates no other room', () async {
    final draft = _Draft();
    final first = draft.createRoom();

    expect(await draft.createRoom(), isA<DraftChatRoomStale>());
    expect(draft.repository.requestedFor, [_bob]);
    expect(draft.state().isSending, isTrue);

    draft.lastCall.complete('!r:s');
    expect(await first, _created('!r:s'));
    expect(draft.state().isSending, isFalse);
  });

  test('a failed send can be tried again', () async {
    final draft = _Draft();
    final failed = draft.createRoom();
    draft.lastCall.completeError(const CreateDirectChatForbiddenException());
    await failed;

    final retried = draft.createRoom();
    draft.lastCall.complete('!r:s');

    expect(await retried, _created('!r:s'));
  });

  test('a request that ends after its draft is gone is stale', () async {
    final draft = _Draft();
    final result = draft.createRoom();

    draft.subscriptions[_bob]!.close();
    await draft.container.pump();
    draft.lastCall.complete('!r:s');

    expect(await result, isA<DraftChatRoomStale>());
    expect(draft.container.exists(draftChatControllerProvider(_bob)), isFalse);
  });

  test('each contact has its own send', () async {
    final draft = _Draft();

    final result = draft.createRoom();

    expect(draft.repository.requestedFor, [_bob]);
    expect(draft.state().isSending, isTrue);
    expect(draft.state(_alice).isSending, isFalse);
    draft.lastCall.complete('!r:s');
    await result;
  });

  test('a draft nobody watches any more starts idle again', () async {
    final draft = _Draft();
    unawaited(draft.createRoom());

    draft.subscriptions[_bob]!.close();
    await draft.container.pump();

    expect(draft.state().isSending, isFalse);
  });
}
