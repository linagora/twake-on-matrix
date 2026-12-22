// ignore_for_file: depend_on_referenced_packages

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/data/repository/activity/activity_mentions_repository.provider.dart';
import 'package:twake_chat/domain/model/activity/activity_item.dart';
import 'package:twake_chat/domain/repository/activity/activity_mentions_repository.dart';

import 'activity_sync_events.dart';
import '../../../providers/fake_active_account.dart';
import '../../datasource_impl/thread/thread_account.dart';

/// THR-M-12 (docs/plan/2026-11-06-threads-mobile-spec.md), slice 2: the
/// mentions come from `/notifications` (`getNotifications`, api.dart:2998),
/// which also covers the history not loaded. A mention is a notification
/// the server highlighted; one in a thread carries its thread (it opens
/// there) and the start of its root.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Written for the threads on: pinned, not left to the default of the flag.
  late bool threadsFlagBefore;
  setUp(() {
    threadsFlagBefore = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = true;
  });
  tearDown(() => AppConfig.threadsEnabled = threadsFlagBefore);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _server = _NotificationsServer();
    _account = ThreadAccount(_server);
    // The room open on screen: all its states (the members) held.
    await _account.receiveRoomState(const []);
    await _account.receiveSync({
      'rooms': {
        'join': {
          teamRoomId: {
            'state': {
              'events': [
                teamNameEvent,
                memberEvent((id: threadOwner, name: 'Me Myself')),
                memberEvent((id: _dan, name: 'Dan Brown')),
              ],
            },
          },
        },
      },
    });
    _server.answer(
      ServerRoute.get('rooms/$teamRoomId/event/${lunchThread.rootEventId}'),
      {
        ...messageEvent((
          id: lunchThread.rootEventId,
          sender: _dan,
          body: 'Lunch on Friday? Pick a place',
          at: 7.utc,
        )),
        'room_id': teamRoomId,
      },
    );
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: activeAccountOverrides(_account),
    );
    addTearDown(container.dispose);
    _repository = container
        .listen(activityMentionsRepositoryProvider, (_, _) {})
        .read();
  });

  test('a mention in a room: who, the room, the message and when', () async {
    _server.notifications = [
      _notification(
        messageEvent((
          id: r'$ask',
          sender: _dan,
          body: '@me can you check?',
          at: 9.utc,
        )),
        _Seen.mention,
      ),
    ];

    final mention = (await _repository.getMentions()).single;

    expect(mention.kind, ActivityKind.mention);
    expect(mention.roomId, teamRoomId);
    expect(mention.roomName, 'Team');
    expect(mention.authorName, 'Dan Brown');
    expect(mention.quote, '@me can you check?');
    expect(mention.eventId, r'$ask');
    expect(mention.time, sameInstant(9.utc));
    expect(mention.threadRootId, isNull);
  });

  test('a mention in a thread carries its thread and the start of its '
      'root', () async {
    _server.notifications = [
      _notification(
        threadReplyEvent((
          id: r'$in_thread',
          sender: _dan,
          body: '@me what do you think?',
          at: (9, 30).utc,
        ), lunchThread),
        _Seen.mention,
      ),
    ];

    final mention = (await _repository.getMentions()).single;

    expect(mention.eventId, r'$in_thread');
    expect(mention.threadRootId, lunchThread.rootEventId);
    expect(mention.threadTitle, startsWith('Lunch on Friday'));
  });

  test('a call started that names the user reads as a call, not as its '
      'event type', () async {
    _server.notifications = [
      _notification(
        callNotificationEvent(
          id: r'$call',
          sender: _dan,
          at: 9.utc,
          mentioned: [threadOwner],
        ),
        _Seen.mention,
      ),
    ];

    final mention = (await _repository.getMentions()).single;

    expect(mention.quote, 'Dan Brown started a call');
  });

  test('a captioned image and a named file keep their caption and file name, '
      'as the chat list shows them', () async {
    _server.notifications = [
      _notification({
        ...messageEvent((
          id: r'$picture',
          sender: _dan,
          body: '@me can you check?',
          at: 9.utc,
        )),
        'content': {
          'msgtype': MessageTypes.Image,
          'body': '@me can you check?',
          'filename': 'chart.png',
          'url': 'mxc://example.org/chart',
        },
      }, _Seen.mention),
      _notification({
        ...messageEvent((
          id: r'$file',
          sender: _dan,
          body: 'report.pdf',
          at: 10.utc,
        )),
        'content': {
          'msgtype': MessageTypes.File,
          'body': 'report.pdf',
          'filename': 'report.pdf',
          'url': 'mxc://example.org/report',
        },
      }, _Seen.mention),
    ];

    final quotes = {
      for (final m in await _repository.getMentions()) m.eventId: m.quote,
    };

    expect(quotes[r'$picture'], '@me can you check?');
    expect(quotes[r'$file'], 'report.pdf');
  });

  test(
    'a ring is not a mention: the chat list never shows it either',
    () async {
      _server.notifications = [
        _notification(
          callNotificationEvent(
            id: r'$ring',
            sender: _dan,
            at: 9.utc,
            ring: true,
            mentioned: [threadOwner],
          ),
          _Seen.mention,
        ),
        _notification(
          messageEvent((
            id: r'$ask',
            sender: _dan,
            body: '@me can you check?',
            at: 10.utc,
          )),
          _Seen.mention,
        ),
      ];

      final mentions = await _repository.getMentions();

      expect(mentions.map((m) => m.eventId), [r'$ask']);
    },
  );

  test('a mention in a thread whose root is a video without a caption names '
      'the video, not the type of its event', () async {
    _server.answer(
      ServerRoute.get('rooms/$teamRoomId/event/${lunchThread.rootEventId}'),
      {
        ...videoEvent((
          id: lunchThread.rootEventId,
          sender: _dan,
          body: '',
          at: 7.utc,
        )),
        'room_id': teamRoomId,
      },
    );
    _server.notifications = [_threadMention()];

    final mention = (await _repository.getMentions()).single;

    expect(mention.threadTitle, '🎥 Dan Brown sent a video');
  });

  test(
    'a notification the server did not highlight is not a mention',
    () async {
      _server.notifications = [
        _notification(
          messageEvent((
            id: r'$plain',
            sender: _dan,
            body: 'lunch is ready',
            at: 9.utc,
          )),
          _Seen.plain,
        ),
        _notification(
          messageEvent((
            id: r'$ask',
            sender: _dan,
            body: '@me can you check?',
            at: 10.utc,
          )),
          _Seen.mention,
        ),
      ];

      final mentions = await _repository.getMentions();

      expect(mentions.map((m) => m.eventId), [r'$ask']);
    },
  );

  test('a mention already read is still listed', () async {
    _server.notifications = [
      _notification(
        messageEvent((
          id: r'$ask',
          sender: _dan,
          body: '@me can you check?',
          at: 9.utc,
        )),
        _Seen.readMention,
      ),
    ];

    expect(await _repository.getMentions(), hasLength(1));
  });

  test('no mention: an empty list', () async {
    _server.notifications = [];

    expect(await _repository.getMentions(), isEmpty);
  });

  // Review of #3625 (activity_mentions_datasource_impl.dart:62): a root that
  // cannot be read leaves the mention without the start of its root; a bug
  // (an `Error`) while reading it is not hidden.
  test('when the root of its thread cannot be read, a mention in a thread is '
      'still listed, without the start of the root', () async {
    _server.fail(
      ServerRoute.get('rooms/$teamRoomId/event/${lunchThread.rootEventId}'),
    );
    _server.notifications = [_threadMention()];

    final mention = (await _repository.getMentions()).single;

    expect(mention.eventId, r'$in_thread');
    expect(mention.threadRootId, lunchThread.rootEventId);
    expect(mention.threadTitle, isNull);
  });

  test('a bug while reading the root of a thread is not hidden: reading the '
      'mentions fails', () async {
    // The root comes back without its event id: reading it throws an Error
    // (a TypeError), not an Exception.
    _server.answer(
      ServerRoute.get('rooms/$teamRoomId/event/${lunchThread.rootEventId}'),
      {
        ...messageEvent((
          id: lunchThread.rootEventId,
          sender: _dan,
          body: 'Lunch on Friday? Pick a place',
          at: 7.utc,
        )),
        'room_id': teamRoomId,
      }..remove('event_id'),
    );
    _server.notifications = [_threadMention()];

    await expectLater(_repository.getMentions(), throwsA(isA<Error>()));
  });

  test('when the server cannot be reached, reading the mentions fails, so '
      'the screen can say so', () async {
    _server.failNotifications = true;

    await expectLater(_repository.getMentions(), throwsA(anything));
  });
}

late ThreadAccount _account;
late _NotificationsServer _server;
late ActivityMentionsRepository _repository;

const _dan = '@dan:example.org';

/// `GET /notifications` answers [notifications], honouring `only=highlight`
/// as Synapse does; every other route is the [RecordingHomeserver]'s.
class _NotificationsServer extends RecordingHomeserver {
  List<Map<String, Object?>> notifications = [];
  bool failNotifications = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!request.url.path.endsWith('/notifications')) {
      return super.send(request);
    }
    calls.add(ServerCall(request));
    if (failNotifications) {
      return _json(500, {'errcode': 'M_UNKNOWN', 'error': 'down'});
    }
    final onlyHighlights = request.url.queryParameters['only'] == 'highlight';
    return _json(200, {
      'notifications': [
        for (final notification in notifications)
          if (!onlyHighlights || notification['_highlight'] == true)
            {...notification}..remove('_highlight'),
      ],
    });
  }

  static http.StreamedResponse _json(int status, Object body) =>
      http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(body))),
        status,
        headers: {'content-type': 'application/json'},
      );
}

/// Dan mentions the user in the lunch thread.
Map<String, Object?> _threadMention() => _notification(
  threadReplyEvent((
    id: r'$in_thread',
    sender: _dan,
    body: '@me what do you think?',
    at: (9, 30).utc,
  ), lunchThread),
  _Seen.mention,
);

/// How the server tells a notification: a mention (highlighted), read or
/// not, or a plain notification.
enum _Seen { mention, readMention, plain }

Map<String, Object?> _notification(Map<String, Object?> event, _Seen seen) {
  final highlight = seen != _Seen.plain;
  return {
    '_highlight': highlight,
    'actions': [
      'notify',
      if (highlight) {'set_tweak': 'highlight'},
      {'set_tweak': 'sound', 'value': 'default'},
    ],
    'event': {...event, 'room_id': teamRoomId},
    'read': seen == _Seen.readMention,
    'room_id': teamRoomId,
    'ts': event['origin_server_ts'],
  };
}
