import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/audio_event_extension.dart';

import '../../fake_client.dart';

Event _audio(Map<String, Object?> content) => Event(
  content: {'msgtype': MessageTypes.Audio, 'body': 'a.mp3', ...content},
  type: EventTypes.Message,
  eventId: r'$a',
  senderId: '@bob:example.org',
  originServerTs: DateTime(2026),
  room: Room(
    id: '!r:example.org',
    client: Client('audio-ext-test', database: MockDatabase()),
  ),
);

void main() {
  group('audioDuration', () {
    test('prefers info.duration', () {
      final event = _audio({
        'info': {'duration': 121000},
        'org.matrix.msc1767.audio': {'duration': 5000},
      });
      expect(event.audioDuration, const Duration(seconds: 121));
    });

    test('falls back to org.matrix.msc1767.audio.duration', () {
      final event = _audio({
        'info': {'size': 10},
        'org.matrix.msc1767.audio': {'duration': 5000},
      });
      expect(event.audioDuration, const Duration(seconds: 5));
    });

    test('is null without a positive duration', () {
      expect(_audio({}).audioDuration, isNull);
      expect(
        _audio({
          'info': {'duration': 0},
        }).audioDuration,
        isNull,
      );
    });
  });

  group('playsInBubble', () {
    test('up to 20 MB, or with no size', () {
      expect(_audio({}).playsInBubble, isTrue);
      expect(
        _audio({
          'info': {'size': 20 * 1024 * 1024},
        }).playsInBubble,
        isTrue,
      );
    });

    test('not above 20 MB', () {
      expect(
        _audio({
          'info': {'size': 20 * 1024 * 1024 + 1},
        }).playsInBubble,
        isFalse,
      );
    });
  });

  test('showsWaveform only with a waveform', () {
    expect(_audio({}).showsWaveform, isFalse);
    expect(
      _audio({
        'org.matrix.msc1767.audio': {'duration': 5000},
      }).showsWaveform,
      isFalse,
    );
    expect(
      _audio({
        'org.matrix.msc1767.audio': {
          'waveform': [1, 2],
        },
      }).showsWaveform,
      isTrue,
    );
  });
}
