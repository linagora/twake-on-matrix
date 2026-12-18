import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/domain/archived_rooms/policy/archived_rooms_policy.dart';

ArchiveEntry _room(String id, {int? leftAt, String name = ''}) => ArchiveEntry(
  roomId: id,
  name: name,
  leftAt: leftAt == null ? null : DateTime.fromMillisecondsSinceEpoch(leftAt),
);

void main() {
  const policy = ArchivedRoomsPolicy();

  for (final (name, record, sdk, shown) in [
    (
      'a room known by both the record and the SDK shows once',
      _room('!a', leftAt: 5),
      _room(
        '!a',
        name: 'Team',
      ).copyWith(hasHistory: true, avatarUrl: 'mxc://a'),
      _room(
        '!a',
        leftAt: 5,
        name: 'Team',
      ).copyWith(hasHistory: true, avatarUrl: 'mxc://a'),
    ),
    (
      'the record wins over the SDK when both know a room',
      _room(
        '!a',
        leftAt: 5,
        name: 'Mine',
      ).copyWith(hasHistory: true, avatarUrl: 'mxc://record'),
      _room('!a', leftAt: 9, name: 'Other').copyWith(avatarUrl: 'mxc://sdk'),
      _room(
        '!a',
        leftAt: 5,
        name: 'Mine',
      ).copyWith(hasHistory: true, avatarUrl: 'mxc://record'),
    ),
    (
      'a direct chat known as such by the SDK stays direct',
      _room('!a', leftAt: 5),
      _room('!a').copyWith(isDirect: true),
      _room('!a', leftAt: 5).copyWith(isDirect: true),
    ),
  ]) {
    test(name, () {
      final merged = policy.merge(
        records: [record],
        legacy: [sdk],
        presentRoomIds: const {},
      );

      expect(merged, [shown]);
    });
  }

  test('joined and invited rooms are left out', () {
    final merged = policy.merge(
      records: [_room('!joined'), _room('!gone')],
      legacy: [_room('!invited')],
      presentRoomIds: const {'!joined', '!invited'},
    );

    expect(merged.map((room) => room.roomId), ['!gone']);
  });

  test(
    'newest departure first, equal times and unknown departures in a stable order',
    () {
      final merged = policy.merge(
        records: [
          _room('!old', leftAt: 1),
          _room('!new', leftAt: 9),
          _room('!tie2', leftAt: 5),
          _room('!tie1', leftAt: 5),
        ],
        legacy: [_room('!z'), _room('!b')],
        presentRoomIds: const {},
      );

      expect(merged.map((room) => room.roomId), [
        '!new',
        '!tie1',
        '!tie2',
        '!old',
        '!b',
        '!z',
      ]);
    },
  );

  test('a room without a name is shown by its id', () {
    expect(_room('!a').displayName, '!a');
    expect(_room('!a', name: 'Team').displayName, 'Team');
  });
}
