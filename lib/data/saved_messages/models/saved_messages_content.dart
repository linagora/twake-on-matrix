import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';

class SavedMessagesContent {
  const SavedMessagesContent({required this.refs, required this.isMalformed});

  factory SavedMessagesContent.fromAccountData(Map<String, Object?>? content) {
    final entries = content?[_messagesKey];
    if (entries == null) {
      return const SavedMessagesContent(refs: [], isMalformed: false);
    }
    if (entries is! List) {
      return const SavedMessagesContent(refs: [], isMalformed: true);
    }
    final refs = [
      for (final entry in entries)
        if (_refOf(entry) case final ref?) ref,
    ];
    return SavedMessagesContent(
      refs: refs,
      isMalformed: refs.length != entries.length,
    );
  }

  static const String accountDataType = 'app.twake.chat.saved_messages';

  static const String _messagesKey = 'messages';

  static const int _maxEpochMilliseconds = 8640000000000000;

  final List<SavedMessageRef> refs;

  final bool isMalformed;

  static Map<String, Object?> toAccountData(
    Map<String, Object?>? latest,
    List<SavedMessageRef> refs,
  ) {
    final entries = switch (latest?[_messagesKey]) {
      null => const <Object?>[],
      final List<Object?> list => list,
      _ => throw const FormatException('Saved messages are not a list'),
    };
    final touched = <(String, String)>{
      for (final ref in SavedMessagesContent.fromAccountData(latest).refs)
        (ref.roomId, ref.eventId),
      for (final ref in refs) (ref.roomId, ref.eventId),
    };
    return {
      ...?latest,
      _messagesKey: [
        for (final ref in refs) _entryOf(ref),
        for (final entry in entries)
          if (_refOf(entry) == null && !touched.contains(_messageOf(entry)))
            entry,
      ],
    };
  }

  static Map<String, Object?> _entryOf(SavedMessageRef ref) => {
    'roomId': ref.roomId,
    'eventId': ref.eventId,
    'savedAt': ref.savedAt.millisecondsSinceEpoch,
  };

  static (String, String)? _messageOf(Object? entry) => switch (entry) {
    {'roomId': final String roomId, 'eventId': final String eventId} => (
      roomId,
      eventId,
    ),
    _ => null,
  };

  static SavedMessageRef? _refOf(Object? entry) => switch (entry) {
    {
      'roomId': final String roomId,
      'eventId': final String eventId,
      'savedAt': final num savedAt,
    }
        when savedAt.isFinite && savedAt.abs() <= _maxEpochMilliseconds =>
      SavedMessageRef(
        roomId: roomId,
        eventId: eventId,
        savedAt: DateTime.fromMillisecondsSinceEpoch(savedAt.toInt()),
      ),
    _ => null,
  };
}
