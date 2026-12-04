import 'package:freezed_annotation/freezed_annotation.dart';

part 'timeline_mention_entry.freezed.dart';

@freezed
abstract class TimelineMentionEntry with _$TimelineMentionEntry {
  const factory TimelineMentionEntry({
    required String eventId,
    required bool mentionsUser,
    required bool isThreadReply,
  }) = _TimelineMentionEntry;
}
