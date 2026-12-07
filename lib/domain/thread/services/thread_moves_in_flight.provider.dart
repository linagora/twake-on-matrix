import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/thread/services/thread_moves_in_flight.dart';

part 'thread_moves_in_flight.provider.g.dart';

@Riverpod(keepAlive: true)
ThreadMovesInFlight threadMovesInFlight(Ref ref) => ThreadMovesInFlight();
