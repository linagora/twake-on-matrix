import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/shared_chats/datasources_impl/shared_chats_datasource_impl.provider.dart';
import 'package:twake_chat/domain/shared_chats/entities/shared_chat.dart';
import 'package:twake_chat/domain/shared_chats/sources/shared_chats_source.dart';
import 'package:twake_chat/pages/shared_chats/providers/shared_chats_provider.dart';

import 'shared_chat_fixture.dart';

const _bob = '@bob:example.org';

class _ActiveAccount extends Notifier<String> {
  @override
  String build() => 'a';

  void switchTo(String id) => state = id;
}

final _activeAccount = NotifierProvider<_ActiveAccount, String>(
  _ActiveAccount.new,
);

class _AccountSource implements SharedChatsSource {
  const _AccountSource(this.account, {this.lateAnswers});

  final String account;
  final StreamController<List<SharedChat>>? lateAnswers;

  @override
  Stream<List<SharedChat>> watchRoomsWith(String userId) =>
      lateAnswers?.stream ??
      Stream.value([
        sharedChatFixture(roomId: '!$account:t', name: 'Room of $account'),
      ]);
}

ProviderContainer _listeningContainer(
  SharedChatsSource Function(String account) sourceFor,
) {
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      sharedChatsSourceProvider.overrideWith(
        (ref) => sourceFor(ref.watch(_activeAccount)),
      ),
    ],
  );
  container.listen(sharedChatsProvider(_bob), (_, _) {});
  return container;
}

String? _listedRoomId(ProviderContainer container) =>
    container.read(sharedChatsProvider(_bob)).value?.single.roomId;

void main() {
  test('lists the chats of the account that became active', () async {
    final container = _listeningContainer(_AccountSource.new);
    await pumpEventQueue();
    expect(_listedRoomId(container), '!a:t');

    container.read(_activeAccount.notifier).switchTo('b');
    await pumpEventQueue();

    expect(_listedRoomId(container), '!b:t');
  });

  test('ignores a late answer of the account that was left', () async {
    final late = StreamController<List<SharedChat>>();
    addTearDown(late.close);
    final container = _listeningContainer(
      (account) => account == 'a'
          ? _AccountSource(account, lateAnswers: late)
          : _AccountSource(account),
    );
    await pumpEventQueue();
    expect(late.hasListener, isTrue);

    container.read(_activeAccount.notifier).switchTo('b');
    await pumpEventQueue();
    expect(late.hasListener, isFalse);
    late.add([sharedChatFixture(roomId: '!stale:t', name: 'Stale')]);
    await pumpEventQueue();

    expect(_listedRoomId(container), '!b:t');
  });
}
