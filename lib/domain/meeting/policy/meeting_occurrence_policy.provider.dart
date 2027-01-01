import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/meeting/datasources_impl/time_zone_offsets_source.provider.dart';
import 'package:twake_chat/domain/meeting/policy/meeting_occurrence_policy.dart';

part 'meeting_occurrence_policy.provider.g.dart';

@Riverpod(keepAlive: true)
MeetingOccurrencePolicy meetingOccurrencePolicy(Ref ref) =>
    MeetingOccurrencePolicy(ref.watch(timeZoneOffsetsSourceProvider));
