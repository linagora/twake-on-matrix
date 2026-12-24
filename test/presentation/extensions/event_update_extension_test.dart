import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/presentation/extensions/event_update_extension.dart';

typedef _Update = ({bool isInitial, bool isUnpin, String? eventId});

const _firstPin = (isInitial: true, isUnpin: false, eventId: null);
const _lastUnpin = (isInitial: false, isUnpin: true, eventId: null);

List<_Update> _updatesOf(
  Map<String, Object?> content, {
  Map<String, Object?>? prevContent,
  EventUpdateType type = EventUpdateType.timeline,
  String eventType = EventTypes.RoomPinnedEvents,
  bool hasUnsigned = true,
}) {
  final updates = <_Update>[];
  EventUpdate(
    roomID: '!room:example.org',
    type: type,
    content: {
      'type': eventType,
      'content': content,
      if (hasUnsigned) 'unsigned': {'age': 1, 'prev_content': ?prevContent},
    },
  ).updatePinnedMessage(
    onPinnedMessageUpdated:
        ({required isInitial, required isUnpin, String? eventId}) => updates
            .add((isInitial: isInitial, isUnpin: isUnpin, eventId: eventId)),
  );
  return updates;
}

void main() {
  group('the first pin of a room', () {
    test('is reported when the event has no previous content', () {
      expect(
        _updatesOf({
          'pinned': [r'$a'],
        }),
        [_firstPin],
      );
    });

    test('is reported when the event has no unsigned data', () {
      expect(
        _updatesOf({
          'pinned': [r'$a'],
        }, hasUnsigned: false),
        [_firstPin],
      );
    });

    test('is reported once when it pins several messages', () {
      expect(
        _updatesOf({
          'pinned': [r'$a', r'$b'],
        }),
        [_firstPin],
      );
    });

    test('is reported when the previous content has no list', () {
      expect(
        _updatesOf({
          'pinned': [r'$a'],
        }, prevContent: {}),
        [_firstPin],
      );
    });

    test('is reported after everything was unpinned', () {
      expect(
        _updatesOf(
          {
            'pinned': [r'$a'],
          },
          prevContent: {'pinned': <String>[]},
        ),
        [_firstPin],
      );
    });

    test('is not reported when it comes from the history', () {
      expect(
        _updatesOf({
          'pinned': [r'$a'],
        }, type: EventUpdateType.history),
        isEmpty,
      );
    });
  });

  test('a second pin is reported with its message', () {
    expect(
      _updatesOf(
        {
          'pinned': [r'$a', r'$b'],
        },
        prevContent: {
          'pinned': [r'$a'],
        },
      ),
      [(isInitial: false, isUnpin: false, eventId: r'$b')],
    );
  });

  test('an unpin is reported with its message', () {
    expect(
      _updatesOf(
        {
          'pinned': [r'$b'],
        },
        prevContent: {
          'pinned': [r'$a', r'$b'],
        },
      ),
      [(isInitial: false, isUnpin: true, eventId: r'$a')],
    );
  });

  test('a content without a list unpins everything', () {
    expect(
      _updatesOf(
        {},
        prevContent: {
          'pinned': [r'$a'],
        },
      ),
      [_lastUnpin],
    );
  });

  test('nothing is reported when no list was ever set', () {
    expect(_updatesOf({}), isEmpty);
  });

  test('another state event is ignored', () {
    expect(
      _updatesOf({
        'pinned': [r'$a'],
      }, eventType: EventTypes.RoomName),
      isEmpty,
    );
  });
}
