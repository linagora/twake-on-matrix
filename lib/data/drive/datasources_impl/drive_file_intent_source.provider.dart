import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_file_intent_source_impl.dart';
import 'package:twake_chat/data/drive/sources/workplace_token_exchange.provider.dart';
import 'package:twake_chat/domain/drive/sources/drive_file_intent_source.dart';

part 'drive_file_intent_source.provider.g.dart';

@Riverpod(keepAlive: true)
DriveFileIntentSource driveFileIntentSource(Ref ref) =>
    DriveFileIntentSourceImpl(ref.watch(workplaceTokenExchangeProvider));
