import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/pages/call/call_controller.dart';
import 'package:twake_chat/pages/call/call_state.dart';
import 'package:twake_chat/pages/call/providers/call_people_provider.dart';

part 'call_ongoing_provider.g.dart';

/// Someone is in the call of [roomId], this device included.
@riverpod
bool callOngoing(Ref ref, String roomId) {
  final call = ref.watch(callControllerProvider);
  if (call is CallConnected && call.roomId == roomId) return true;
  return ref.watch(callPeopleProvider(roomId)).value?.isNotEmpty ?? false;
}
