import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/archived_rooms/models/archived_rooms_content.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';

Map<String, Object?> _entry(String id, {int leftAt = 1}) => {
  'roomId': id,
  'name': 'Room $id',
  'isDirect': false,
  'leftAt': leftAt,
};

List<Object?> _ids(Map<String, Object?> content) => [
  for (final room in content['rooms'] as List) (room as Map)['roomId'],
];

DateTime _at(int milliseconds) =>
    DateTime.fromMillisecondsSinceEpoch(milliseconds);

class _Harness {
  void readsTheShapeReactWritesBan() {
    final rooms = ArchivedRoomsContent.parse({
      'rooms': [
        {
          ..._entry('!a', leftAt: 42),
          'isDirect': true,
          'avatarUrl': 'mxc://example.org/a',
          'ban': {'by': 'Bob', 'reason': 'spam'},
        },
      ],
    });

    expect(rooms, [
      ArchiveEntry(
        roomId: '!a',
        name: 'Room !a',
        isDirect: true,
        leftAt: DateTime.fromMillisecondsSinceEpoch(42),
        avatarUrl: 'mxc://example.org/a',
        ban: const ArchiveBan(by: 'Bob', reason: 'spam'),
      ),
    ]);
  }

  void skipsEntriesWithoutARoomId() {
    expect(ArchivedRoomsContent.parse(null), isEmpty);
    expect(ArchivedRoomsContent.parse({'rooms': 'no'}), isEmpty);
    expect(
      ArchivedRoomsContent.parse({
        'rooms': [
          3,
          {'name': 'x'},
          _entry('!a'),
        ],
      }).map((room) => room.roomId),
      ['!a'],
    );
  }

  void aDepartureTimeOutsideTheDatesDart() {
    const latest = 8640000000000000;

    final rooms = ArchivedRoomsContent.parse({
      'rooms': [
        {'roomId': '!a', 'leftAt': latest + 1},
        {'roomId': '!b', 'leftAt': -latest - 1},
        {'roomId': '!c', 'leftAt': 1e300},
        {'roomId': '!e', 'leftAt': -9223372036854775808},
        {'roomId': '!d', 'leftAt': latest},
      ],
    });

    expect(rooms.map((room) => room.roomId), ['!a', '!b', '!c', '!e', '!d']);
    expect(rooms.map((room) => room.leftAt), [
      null,
      null,
      null,
      null,
      DateTime.fromMillisecondsSinceEpoch(latest),
    ]);
  }

  void aNewRecordGoesFirstAndKeeps() {
    final content = ArchivedRoomsContent.upsert({
      'version': 2,
      'rooms': [
        _entry('!other'),
        {..._entry('!a'), 'avatarUrl': 'mxc://old', 'note': 'keep'},
      ],
    }, const ArchiveEntry(roomId: '!a', name: 'New'));

    expect(content['version'], 2);
    expect(_ids(content), ['!a', '!other']);
    final first = (content['rooms'] as List).first as Map;
    expect(first['name'], 'New');
    expect(first['note'], 'keep');
    expect(first['avatarUrl'], 'mxc://old');
    expect(first['leftAt'], 1);
  }

  void theDepartureTimeGivenIsWritten() {
    final content = ArchivedRoomsContent.upsert(
      {
        'rooms': [_entry('!a')],
      },
      ArchiveEntry(
        roomId: '!a',
        leftAt: DateTime.fromMillisecondsSinceEpoch(9),
      ),
    );

    expect(((content['rooms'] as List).single as Map)['leftAt'], 9);
  }

  void aLaterPlainDepartureDropsAnOld() {
    final content = ArchivedRoomsContent.upsert({
      'rooms': [
        {
          ..._entry('!a'),
          'ban': {'by': 'Bob', 'reason': null},
        },
      ],
    }, const ArchiveEntry(roomId: '!a'));

    expect((content['rooms'] as List).single, isNot(contains('ban')));
  }

  void keepsTheLatest200Records() {
    final content = ArchivedRoomsContent.upsert({
      'rooms': [for (var i = 0; i < 200; i++) _entry('!$i')],
    }, ArchiveEntry(roomId: '!new', leftAt: _at(2)));

    expect(_ids(content), hasLength(200));
    expect(_ids(content).first, '!new');
    expect(_ids(content), isNot(contains('!199')));
  }

  void recordsAreKeptByDepartureTime() {
    final content = ArchivedRoomsContent.upsert({
      'rooms': [
        {'roomId': '!unknown', 'note': 'keep'},
        _entry('!old', leftAt: 1000),
        _entry('!new', leftAt: 3000),
      ],
    }, ArchiveEntry(roomId: '!middle', leftAt: _at(2000)));

    expect(_ids(content), ['!new', '!middle', '!old', '!unknown']);
    expect((content['rooms'] as List).last, containsPair('note', 'keep'));
  }

  void theCapDropsTheOldestDeparture() {
    final content = ArchivedRoomsContent.upsert({
      'rooms': [for (var i = 0; i < 200; i++) _entry('!$i', leftAt: 1000 + i)],
    }, ArchiveEntry(roomId: '!older', leftAt: _at(1)));

    expect(_ids(content), hasLength(200));
    expect(_ids(content).first, '!199');
    expect(_ids(content), isNot(contains('!older')));
  }

  void removingOneRecordLeavesTheOthers() {
    final content = ArchivedRoomsContent.remove({
      'rooms': [_entry('!a'), _entry('!b')],
    }, '!a');

    expect(_ids(content), ['!b']);
  }
}

void main() {
  final harness = _Harness();
  test(
    'reads the shape React writes, ban and picture included',
    harness.readsTheShapeReactWritesBan,
  );
  test(
    'skips entries without a room id and tolerates unreadable content',
    harness.skipsEntriesWithoutARoomId,
  );
  test(
    'a departure time outside the dates Dart can hold is left out',
    harness.aDepartureTimeOutsideTheDatesDart,
  );
  test(
    'a new record goes first and keeps what other clients wrote',
    harness.aNewRecordGoesFirstAndKeeps,
  );
  test(
    'the departure time given is written as React reads it',
    harness.theDepartureTimeGivenIsWritten,
  );
  test(
    'a later plain departure drops an old ban',
    harness.aLaterPlainDepartureDropsAnOld,
  );
  test('keeps the latest 200 records', harness.keepsTheLatest200Records);
  test(
    'records are kept by departure time, an unknown one last',
    harness.recordsAreKeptByDepartureTime,
  );
  test(
    'the 200 cap drops the oldest departure, not the last one processed',
    harness.theCapDropsTheOldestDeparture,
  );
  test(
    'removing one record leaves the others',
    harness.removingOneRecordLeavesTheOthers,
  );
}
