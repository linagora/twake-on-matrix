import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/saved_messages/sources/saved_messages_sessions.dart';

part 'saved_messages_sessions.provider.g.dart';

@Riverpod(keepAlive: true)
SavedMessagesSessions savedMessagesSessions(Ref ref) => SavedMessagesSessions();
