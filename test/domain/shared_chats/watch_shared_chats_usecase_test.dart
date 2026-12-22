import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/shared_chats/entities/shared_chat.dart';
import 'package:twake_chat/domain/shared_chats/sources/shared_chats_source.dart';
import 'package:twake_chat/domain/shared_chats/usecases/watch_shared_chats_usecase.dart';

class _Source implements SharedChatsSource {
  _Source(this.emissions);

  final List<List<SharedChat>> emissions;

  @override
  Stream<List<SharedChat>> watchRoomsWith(String userId) =>
      Stream.fromIterable(emissions);
}

SharedChat _chat(String roomId, {String name = 'Team', int day = 1}) =>
    SharedChat(
      roomId: roomId,
      name: name,
      isNamed: true,
      personName: 'Bob',
      memberCount: 3,
      hasMessage: true,
      lastActivity: DateTime(2026, 1, day),
    );

Future<List<String>> _idsOf(List<SharedChat> rooms) async {
  final useCase = WatchSharedChatsUseCase(_Source([rooms]));
  final selected = await useCase.execute('@bob:t').single;
  return [for (final chat in selected) chat.roomId];
}

void main() {
  test('lists the newest activity first', () async {
    final ids = await _idsOf([
      _chat('old', day: 1),
      _chat('new', day: 3),
      _chat('middle', day: 2),
    ]);

    expect(ids, ['new', 'middle', 'old']);
  });

  test('drops a two member room named after the person or silent', () async {
    final ids = await _idsOf([
      _chat('named after', name: 'bob').copyWith(memberCount: 2),
      _chat('silent').copyWith(memberCount: 2, hasMessage: false),
      _chat('named pair', name: 'Lunch').copyWith(memberCount: 2),
    ]);

    expect(ids, ['named pair']);
  });

  test('drops an unnamed two member room and keeps a bigger one', () async {
    final unnamed = _chat(
      'pair',
      name: 'Group with Bob',
    ).copyWith(isNamed: false);
    final ids = await _idsOf([
      unnamed.copyWith(memberCount: 2),
      unnamed.copyWith(roomId: 'trio'),
    ]);

    expect(ids, ['trio']);
  });

  test('keeps a bigger room that is silent or named after them', () async {
    final ids = await _idsOf([
      _chat('silent', day: 2).copyWith(hasMessage: false),
      _chat('named after', name: 'Bob'),
    ]);

    expect(ids, ['silent', 'named after']);
  });

  test('lists a room once and keeps rooms sharing a name', () async {
    final ids = await _idsOf([_chat('a'), _chat('a'), _chat('b')]);

    expect(ids, ['a', 'b']);
  });

  test('does not repeat an unchanged list', () async {
    final useCase = WatchSharedChatsUseCase(
      _Source([
        [_chat('a')],
        [_chat('a')],
        [_chat('a', name: 'Renamed')],
      ]),
    );

    final emissions = await useCase.execute('@bob:t').toList();

    expect(
      [for (final list in emissions) list.single.name],
      ['Team', 'Renamed'],
    );
  });
}
