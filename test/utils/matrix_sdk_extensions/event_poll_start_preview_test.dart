import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/matrix_events/poll_event_types.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';

import '../../fake_client.dart';

void main() {
  late Room room;
  final l10n = lookupL10n(const Locale('en'));

  Event start(String type, {Map<String, Object?>? unsigned}) => Event(
    content: const {},
    type: type,
    eventId: r'$poll',
    senderId: '@alice:example.org',
    originServerTs: DateTime.fromMillisecondsSinceEpoch(1000),
    unsigned: unsigned,
    room: room,
  );

  Event removed(String type) => start(
    type,
    unsigned: {
      'redacted_because': {
        'type': EventTypes.Redaction,
        'content': const <String, Object?>{},
        'event_id': r'$redaction',
        'sender': '@alice:example.org',
        'origin_server_ts': 2000,
      },
    },
  );

  setUpAll(() async {
    room = Room(id: '!room:example.org', client: await getClient());
  });

  for (final type in PollEventTypes.starts) {
    test('$type says who started the poll in the chat list', () async {
      final event = start(type);
      final expected = l10n.startedAPoll(
        event.senderFromMemoryOrFallback.calcDisplayname(),
      );

      expect(event.calcLocalizedBodyFallbackRemoveBreakLine(l10n), expected);
      expect(await event.calcLocalizedBodyRemoveBreakLine(l10n), expected);
    });

    test('a removed $type no longer says a poll was started', () async {
      final event = removed(type);
      final started = l10n.startedAPoll(
        event.senderFromMemoryOrFallback.calcDisplayname(),
      );

      expect(event.redacted, isTrue);
      expect(
        event.calcLocalizedBodyFallbackRemoveBreakLine(l10n),
        isNot(started),
      );
      expect(
        await event.calcLocalizedBodyRemoveBreakLine(l10n),
        isNot(started),
      );
    });
  }
}
