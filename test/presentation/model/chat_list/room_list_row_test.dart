import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/spaces/room_list_entry.dart';
import 'package:twake_chat/domain/spaces/space_models.dart';
import 'package:twake_chat/presentation/model/chat_list/room_list_row.dart';

RoomListEntry _space(
  String id, {
  bool isFavourite = false,
  int unread = 0,
  List<String> parents = const [],
  bool canAdd = false,
}) => _room(
  id,
  isFavourite: isFavourite,
  unread: unread,
  parents: parents,
).copyWith(kind: RoomKind.space, canAddChildren: canAdd);

RoomListEntry _room(
  String id, {
  bool isFavourite = false,
  int unread = 0,
  List<String> parents = const [],
}) => RoomListEntry(
  id: id,
  isFavourite: isFavourite,
  unreadCount: unread,
  parentSpaceIds: parents,
);

RoomListEntry _mentioned(
  String id, {
  required int mentions,
  int unread = 0,
  List<String> parents = const [],
}) => _room(
  id,
  unread: unread,
  parents: parents,
).copyWith(mentionCount: mentions);

const _dm = RoomListEntry(id: '!dm', kind: RoomKind.direct);

String _shape(List<RoomListRow> rows) => rows
    .map(
      (row) => switch (row) {
        RoomListRoomRow(:final entry) ||
        RoomListSpaceRow(:final entry) => '${row.depth}:${entry.id}',
        RoomListJoinableRow(:final subspace) =>
          '${row.depth}:join ${subspace.roomId}',
        RoomListAddRow(:final spaceId) => '${row.depth}:add $spaceId',
        RoomListSectionTitleRow(:final kind) => '# ${kind.name}',
      },
    )
    .join(' ');

RoomListSpaceRow _spaceRow(List<RoomListRow> rows, String id) =>
    rows.whereType<RoomListSpaceRow>().singleWhere((row) => row.entry.id == id);

void main() {
  _buildRoomListRowsTests();
  _buildRoomListRowsPinnedTests();
  _buildRoomListRowsJoinableTests();
  _buildRoomListRowsAddRowTests();
  _buildRoomListRowsEmptyFoldedSpaceTests();
  _buildRoomListRowsRoomCountTests();
  _buildSectionedRoomListRowsTests();
  _buildSectionedRoomListRowsSpacesTests();
  _buildSectionedRoomListRowsDirectsTests();
}

// A space with nothing to fold counts as open, even when its id is in the
// folded set: no chevron to open it, so the add line must stay reachable.
void _buildRoomListRowsEmptyFoldedSpaceTests() {
  group('buildRoomListRows, a space with nothing to fold', () {
    test('whenItsIdIsFoldedAndTheUserMayAdd_offersTheAddRow', () {
      final rows = buildRoomListRows(
        [_space('!s', canAdd: true)],
        foldedSpaceIds: const {'!s'},
      );

      expect(_shape(rows), '0:!s 1:add !s');
      expect(_spaceRow(rows, '!s').fold, SpaceFold.none);
    });

    test('whenItsIdIsFoldedAndTheUserMayNotAdd_hasNoAddRow', () {
      final rows = buildRoomListRows(
        [_space('!s')],
        foldedSpaceIds: const {'!s'},
      );

      expect(_shape(rows), '0:!s');
      expect(_spaceRow(rows, '!s').fold, SpaceFold.none);
    });

    test('whenItStillHasAChild_staysFoldedWithoutAddRow', () {
      final rows = buildRoomListRows(
        [
          _space('!s', canAdd: true),
          _room('!c', parents: ['!s']),
        ],
        foldedSpaceIds: const {'!s'},
      );

      expect(_shape(rows), '0:!s');
      expect(_spaceRow(rows, '!s').fold, SpaceFold.folded);
    });
  });
}

void _buildRoomListRowsAddRowTests() {
  group('buildRoomListRows', () {
    group('whenTheUserMayAddToAnOpenSpace', () {
      test('endsTheSpaceWithAnAddRowAfterItsLastRoom', () {
        final rows = buildRoomListRows([
          _space('!s', canAdd: true),
          _room('!c', parents: ['!s']),
          _room('!d', parents: ['!s']),
          _dm,
        ]);

        expect(_shape(rows), '0:!s 1:!c 1:!d 1:add !s 0:!dm');
      });

      test('putsTheAddRowAfterTheRoomsOfANestedSubSpace', () {
        final rows = buildRoomListRows([
          _space('!s', canAdd: true),
          _space('!sub', parents: ['!s']),
          _room('!c', parents: ['!sub']),
        ]);

        expect(_shape(rows), '0:!s 1:!sub 2:!c 1:add !s');
      });

      test('putsTheAddRowAfterTheSubSpacesToJoin', () {
        final rows = buildRoomListRows(
          [_space('!s', canAdd: true)],
          joinableBySpace: const {
            '!s': [SpaceChannel(roomId: '!sub', name: 'Sub')],
          },
        );

        expect(_shape(rows), '0:!s 1:join !sub 1:add !s');
      });

      test('offersToAddToASpaceThatHoldsNothing', () {
        final rows = buildRoomListRows([_space('!s', canAdd: true)]);

        expect(_shape(rows), '0:!s 1:add !s');
      });

      test('keepsTheAddRowsOfTwoSpacesApart', () {
        final rows = buildRoomListRows([
          _space('!s', canAdd: true),
          _space('!t', canAdd: true),
        ]);

        expect(_shape(rows), '0:!s 1:add !s 0:!t 1:add !t');
        expect(rows.map((row) => row.key).toSet(), hasLength(rows.length));
      });

      test('whenFolded_hasNoAddRow', () {
        final rows = buildRoomListRows(
          [
            _space('!s', canAdd: true),
            _room('!c', parents: ['!s']),
          ],
          foldedSpaceIds: const {'!s'},
        );

        expect(_shape(rows), '0:!s');
      });
    });

    test('whenTheUserMayNotAdd_hasNoAddRow', () {
      final rows = buildRoomListRows([
        _space('!s'),
        _room('!c', parents: ['!s']),
      ]);

      expect(_shape(rows), '0:!s 1:!c');
    });

    // The line replaces the « + » of the row, which only a top space had.
    test('whenTheUserMayAddToASubSpace_offersItOnTheTopSpaceOnly', () {
      final rows = buildRoomListRows([
        _space('!s'),
        _space('!sub', parents: ['!s'], canAdd: true),
        _room('!c', parents: ['!sub']),
      ]);

      expect(_shape(rows), '0:!s 1:!sub 2:!c');
    });

    test('whenAddRowsAreNotShown_hasNoAddRow', () {
      final rows = buildRoomListRows([
        _space('!s', canAdd: true),
        _room('!c', parents: ['!s']),
      ], showsAddRows: false);

      expect(_shape(rows), '0:!s 1:!c');
    });
  });

  group('buildSectionedRoomListRows', () {
    test('endsAnOpenSpaceWithAnAddRow', () {
      final rows = buildSectionedRoomListRows([
        _space('!s', canAdd: true),
        _room('!c', parents: ['!s']),
      ]);

      expect(_shape(rows), '# spaces 0:!s 1:!c 1:add !s');
    });

    test('whenAddRowsAreNotShown_hasNoAddRow', () {
      final rows = buildSectionedRoomListRows([
        _space('!s', canAdd: true),
        _room('!c', parents: ['!s']),
      ], showsAddRows: false);

      expect(_shape(rows), '# spaces 0:!s 1:!c');
    });
  });
}

void _buildRoomListRowsRoomCountTests() {
  group('buildRoomListRows', () {
    test('spaceRow_countsTheRoomsOfTheSpace', () {
      final rows = buildRoomListRows([
        _space('!s'),
        _room('!c', parents: ['!s']),
        _room('!d', parents: ['!s']),
        _dm,
      ]);

      expect(_spaceRow(rows, '!s').roomCount, 2);
    });

    test('spaceRow_whenFolded_countsTheSameRooms', () {
      final rows = buildRoomListRows(
        [
          _space('!s'),
          _room('!c', parents: ['!s']),
          _room('!d', parents: ['!s']),
        ],
        foldedSpaceIds: const {'!s'},
      );

      expect(_spaceRow(rows, '!s').roomCount, 2);
    });

    // As the unread count of a folded space: what its sub-spaces hold is in,
    // and a sub-space is no room.
    test('spaceRow_countsTheRoomsOfItsSubSpacesNotTheSubSpaces', () {
      final rows = buildRoomListRows([
        _space('!s'),
        _space('!sub', parents: ['!s']),
        _room('!c', parents: ['!sub']),
        _room('!d', parents: ['!s']),
      ]);

      expect(_spaceRow(rows, '!s').roomCount, 2);
      expect(_spaceRow(rows, '!sub').roomCount, 1);
    });

    test('spaceRow_countsAPinnedRoomOfTheSpace', () {
      final rows = buildRoomListRows(
        [
          _space('!s'),
          _room('!c', parents: ['!s'], isFavourite: true),
          _room('!d', parents: ['!s']),
        ],
        foldedSpaceIds: const {'!s'},
      );

      expect(_spaceRow(rows, '!s').roomCount, 2);
    });

    test('spaceRow_whenSpaceHoldsNothing_countsNoRoom', () {
      final rows = buildRoomListRows([_space('!s')]);

      expect(_spaceRow(rows, '!s').roomCount, 0);
    });
  });
}

void _buildRoomListRowsTests() {
  group('buildRoomListRows', () {
    test('whenAChannelIsRecent_placesItsSpaceThere', () {
      final rows = buildRoomListRows([
        _room('!recent', parents: ['!quiet']),
        _dm,
        _space('!quiet'),
      ]);

      expect(_shape(rows), '0:!quiet 1:!recent 0:!dm');
    });

    test('whenFolded_hidesWhatItHoldsAndCountsIt', () {
      final rows = buildRoomListRows(
        [
          _space('!s', unread: 1),
          _space('!sub', parents: ['!s']),
          _mentioned('!c', parents: ['!sub'], unread: 2, mentions: 1),
          _room('!d', parents: ['!s'], unread: 4),
        ],
        foldedSpaceIds: const {'!s'},
      );

      final row = rows.single as RoomListSpaceRow;
      expect(row.entry.id, '!s');
      expect(row.fold, SpaceFold.folded);
      expect(row.unreadCount, 7);
    });

    test('whenOpen_countsItselfAlone', () {
      final rows = buildRoomListRows([
        _space('!s', unread: 1),
        _room('!c', parents: ['!s'], unread: 2),
      ]);

      final row = rows.first as RoomListSpaceRow;
      expect(row.fold, SpaceFold.open);
      expect(row.unreadCount, 1);
    });

    test('whenSpaceHoldsNothing_hasNothingToFold', () {
      final rows = buildRoomListRows([_space('!s')]);

      expect((rows.single as RoomListSpaceRow).fold, SpaceFold.none);
    });

    test('whenSubSpaceIsFolded_keepsItsParentOpen', () {
      final rows = buildRoomListRows(
        [
          _space('!s'),
          _space('!sub', parents: ['!s']),
          _room('!c', parents: ['!sub']),
        ],
        foldedSpaceIds: const {'!sub'},
      );

      expect(_shape(rows), '0:!s 1:!sub');
    });
  });
}

void _buildRoomListRowsPinnedTests() {
  group('buildRoomListRows', () {
    test('whenChannelIsPinned_showsOnTopAndInItsSpace', () {
      final rows = buildRoomListRows([
        _space('!s'),
        _room('!c', parents: ['!s'], isFavourite: true),
      ]);

      expect(_shape(rows), '0:!c 0:!s 1:!c');
      expect(rows.map((row) => row.key).toSet(), hasLength(3));
    });

    test('whenPinnedChannelHasNoSpace_showsOnce', () {
      final rows = buildRoomListRows([_room('!c', isFavourite: true)]);

      expect(_shape(rows), '0:!c');
    });

    test('whenSpaceIsPinned_showsOnceOnTopWithItsChannels', () {
      final rows = buildRoomListRows([
        _dm,
        _space('!s', isFavourite: true),
        _room('!c', parents: ['!s']),
      ]);

      expect(_shape(rows), '0:!s 1:!c 0:!dm');
    });

    test('whenSpaceIsFolded_doesNotCountItsPinnedChannelAgain', () {
      final rows = buildRoomListRows(
        [
          _space('!s'),
          _room('!c', parents: ['!s'], isFavourite: true, unread: 3),
          _room('!d', parents: ['!s'], unread: 1),
        ],
        foldedSpaceIds: const {'!s'},
      );

      expect(_shape(rows), '0:!c 0:!s');
      expect((rows.last as RoomListSpaceRow).unreadCount, 1);
    });
  });
}

void _buildRoomListRowsJoinableTests() {
  group('buildRoomListRows', () {
    group('whenASubSpaceIsJoinable', () {
      const subspace = SpaceChannel(roomId: '!sub', name: 'Sub');
      const joinable = {
        '!s': [subspace],
      };

      test('showsItUnderItsOpenSpace', () {
        final rows = buildRoomListRows([
          _space('!s'),
        ], joinableBySpace: joinable);

        expect(_shape(rows), '0:!s 1:join !sub');
        expect((rows.first as RoomListSpaceRow).fold, SpaceFold.open);
        expect((rows.last as RoomListJoinableRow).parentSpaceId, '!s');
      });

      test('whenTwoSpacesListIt_keepsTheirRowsApart', () {
        final rows = buildRoomListRows(
          [_space('!s'), _space('!t')],
          joinableBySpace: const {
            '!s': [subspace],
            '!t': [subspace],
          },
        );

        expect(rows.map((row) => row.key).toSet(), hasLength(rows.length));
      });

      test('hidesItOnceFoldedButCanOpen', () {
        final rows = buildRoomListRows(
          [_space('!s')],
          foldedSpaceIds: const {'!s'},
          joinableBySpace: joinable,
        );

        expect(_shape(rows), '0:!s');
        expect((rows.single as RoomListSpaceRow).fold, SpaceFold.folded);
      });

      test('doesNotOfferItAgainOnceJoined', () {
        final rows = buildRoomListRows([
          _space('!s'),
          _space('!sub', parents: ['!s']),
        ], joinableBySpace: joinable);

        expect(_shape(rows), '0:!s 1:!sub');
      });
    });
  });
}

// The order « sections »: the pinned rooms first under no title, then
// unread, spaces, groups and direct chats, each under its title. A space keeps
// its rooms under it, read or not, pinned or not.
void _buildSectionedRoomListRowsTests() {
  group('buildSectionedRoomListRows', () {
    test('whenNothingIsListed_showsNoRowNorTitle', () {
      expect(buildSectionedRoomListRows([]), isEmpty);
    });

    test('showsUnreadSpacesGroupsThenDirects_eachUnderItsTitle', () {
      final rows = buildSectionedRoomListRows([
        _dm,
        _room('!team'),
        _space('!s'),
        const RoomListEntry(
          id: '!alice',
          kind: RoomKind.direct,
          unreadCount: 1,
        ),
        _room('!ops'),
      ]);

      expect(
        _shape(rows),
        '# unread 0:!alice # spaces 0:!s # groups 0:!team 0:!ops # directs 0:!dm',
      );
    });

    test('leavesOutTheTitleOfAnEmptySection', () {
      final rows = buildSectionedRoomListRows([_room('!team'), _dm]);

      expect(_shape(rows), '# groups 0:!team # directs 0:!dm');
    });

    test('whenARoomIsPinned_showsItOnTopUnderNoTitle_andNotInItsSection', () {
      final rows = buildSectionedRoomListRows([
        _room('!g'),
        _room('!p', isFavourite: true),
        _dm,
      ]);

      expect(_shape(rows), '0:!p # groups 0:!g # directs 0:!dm');
    });

    test('givesEachRowItsOwnKey', () {
      final rows = buildSectionedRoomListRows([
        _space('!s'),
        _room('!c', parents: ['!s'], isFavourite: true),
        _room('!u', unread: 1),
        _room('!g'),
        _dm,
      ]);

      final keys = rows.map((row) => row.key).toList();
      expect(keys.toSet().length, keys.length, reason: '$keys');
    });
  });
}

void _buildSectionedRoomListRowsSpacesTests() {
  group('buildSectionedRoomListRows', () {
    test('whenARoomInASpaceIsPinned_showsItOnTopAndInItsSpace', () {
      final rows = buildSectionedRoomListRows([
        _space('!s'),
        _room('!c', parents: ['!s'], isFavourite: true),
        _room('!g'),
      ]);

      expect(_shape(rows), '0:!c # spaces 0:!s 1:!c # groups 0:!g');
    });

    test(
      'whenEverySpaceIsPinned_showsThemOnTopWithTheirRooms_andNoSpacesTitle',
      () {
        final rows = buildSectionedRoomListRows([
          _space('!s1', isFavourite: true),
          _room('!c', parents: ['!s1']),
          _space('!s2', isFavourite: true),
          _room('!g'),
        ]);

        expect(_shape(rows), '0:!s1 1:!c 0:!s2 # groups 0:!g');
      },
    );

    test('whenARoomInASpaceIsUnread_keepsItUnderItsSpace_notInUnread', () {
      final rows = buildSectionedRoomListRows([
        _room('!c', parents: ['!s'], unread: 3),
        _space('!s'),
        _room('!u', unread: 1),
      ]);

      expect(_shape(rows), '# unread 0:!u # spaces 0:!s 1:!c');
    });

    test('whenTheOnlyUnreadRoomIsInASpace_showsNoUnreadTitle', () {
      final rows = buildSectionedRoomListRows([
        _room('!c', parents: ['!s'], unread: 3),
        _space('!s'),
        _room('!g'),
      ]);

      expect(_shape(rows), '# spaces 0:!s 1:!c # groups 0:!g');
    });

    test('whenASpaceIsUnread_keepsItUnderSpaces', () {
      final rows = buildSectionedRoomListRows([
        _space('!s', unread: 2),
        _room('!g'),
      ]);

      expect(_shape(rows), '# spaces 0:!s # groups 0:!g');
    });

    // A sub-space shows under its space: once that space is pinned, nothing
    // is left for a « spaces » section (review of #3825).
    test('whenAPinnedSpaceHoldsASubSpace_showsNoEmptySpacesTitle', () {
      final rows = buildSectionedRoomListRows([
        _space('!s', isFavourite: true),
        _space('!sub', parents: ['!s']),
        _room('!g'),
      ]);

      expect(_shape(rows), '0:!s 1:!sub # groups 0:!g');
    });
  });
}

// A direct chat (a person or a bot) is never put under a space, even when it
// names one: it stays in the direct chats, in the order of the sections, and
// never drops out of the list (review of #3825).
void _buildSectionedRoomListRowsDirectsTests() {
  group('buildSectionedRoomListRows', () {
    for (final (kind, name) in [
      (RoomKind.direct, 'Direct'),
      (RoomKind.bot, 'Bot'),
    ]) {
      RoomListEntry chatIn(String spaceId) =>
          RoomListEntry(id: '!dm', kind: kind, parentSpaceIds: [spaceId]);

      test('whenA${name}ChatNamesAPinnedSpace_keepsItInDirects', () {
        final rows = buildSectionedRoomListRows([
          _space('!s', isFavourite: true),
          chatIn('!s'),
          _room('!g'),
        ]);

        expect(_shape(rows), '0:!s # groups 0:!g # directs 0:!dm');
      });

      test('whenA${name}ChatNamesASpace_keepsItInDirects_notUnderIt', () {
        final rows = buildSectionedRoomListRows([
          chatIn('!s'),
          _space('!s'),
          _room('!g'),
        ]);

        expect(_shape(rows), '# spaces 0:!s # groups 0:!g # directs 0:!dm');
      });
    }
  });
}
