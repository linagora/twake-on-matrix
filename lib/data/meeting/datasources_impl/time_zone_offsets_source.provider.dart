import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/meeting/datasources_impl/time_zone_offsets_source_impl.dart';
import 'package:twake_chat/domain/meeting/sources/time_zone_offsets_source.dart';

part 'time_zone_offsets_source.provider.g.dart';

@Riverpod(keepAlive: true)
TimeZoneOffsetsSource timeZoneOffsetsSource(Ref ref) =>
    TimeZoneOffsetsSourceImpl();
