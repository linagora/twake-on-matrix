import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/unread_mention/models/timeline_mention_entry_mapper.dart';

part 'timeline_mention_entry_mapper.provider.g.dart';

@riverpod
TimelineMentionEntryMapper timelineMentionEntryMapper(Ref ref) =>
    const TimelineMentionEntryMapper();
