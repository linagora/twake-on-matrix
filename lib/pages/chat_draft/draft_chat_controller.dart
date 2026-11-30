import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/direct_chat/exceptions/create_direct_chat_exception.dart';
import 'package:twake_chat/domain/direct_chat/usecases/create_direct_chat_usecase.provider.dart';
import 'package:twake_chat/pages/chat_draft/states/draft_chat_room_result.dart';
import 'package:twake_chat/pages/chat_draft/states/draft_chat_state.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/report_failure_provider.dart';

part 'draft_chat_controller.g.dart';

@riverpod
class DraftChatController extends _$DraftChatController {
  int _latestRequest = 0;

  @override
  DraftChatState build(String contactMxId) => const DraftChatState();

  Future<DraftChatRoomResult> createRoom() async {
    final request = ++_latestRequest;
    final client = ref.read(activeMatrixClientProvider);
    state = state.copyWith(isSending: true);
    final result = await _createDirectChat();
    if (!ref.mounted || request != _latestRequest) {
      return const DraftChatRoomStale();
    }
    state = state.copyWith(isSending: false);
    if (!identical(ref.read(activeMatrixClientProvider), client)) {
      return const DraftChatRoomStale();
    }
    return result;
  }

  Future<DraftChatRoomResult> _createDirectChat() async {
    final reportFailure = ref.read(reportFailureProvider);
    try {
      final roomId = await ref
          .read(createDirectChatUseCaseProvider)
          .execute(contactMxId: contactMxId);
      return DraftChatRoomCreated(roomId);
    } on CreateDirectChatRoomMismatchException {
      return const DraftChatRoomUnusable();
    } on CreateDirectChatException {
      return const DraftChatRoomFailed();
    } catch (error, stackTrace) {
      reportFailure(error, stackTrace, 'DraftChatController::createRoom');
      return const DraftChatRoomFailed();
    }
  }
}
