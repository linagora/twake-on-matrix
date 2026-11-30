import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/chat_draft/draft_chat_controller.dart';
import 'package:twake_chat/pages/chat_draft/states/draft_chat_state.dart';

const _bob = '@bob:s';
const _alice = '@alice:s';

ProviderContainer _container() {
  final container = ProviderContainer.test(retry: (_, _) => null);
  for (final contact in [_bob, _alice]) {
    container.listen(draftChatControllerProvider(contact), (_, _) {});
  }
  return container;
}

DraftChatController _controller(ProviderContainer container, String contact) =>
    container.read(draftChatControllerProvider(contact).notifier);

DraftChatState _state(ProviderContainer container, String contact) =>
    container.read(draftChatControllerProvider(contact));

void main() {
  test('a new draft is idle with the emoji picker hidden', () {
    final container = _container();

    expect(_state(container, _bob), const DraftChatState());
    expect(_state(container, _bob).isSending, isFalse);
    expect(_state(container, _bob).isEmojiPickerVisible, isFalse);
  });

  test('a send in progress blocks the draft until it ends', () {
    final container = _container();

    _controller(container, _bob).startSending();
    expect(_state(container, _bob).isSending, isTrue);

    _controller(container, _bob).stopSending();
    expect(_state(container, _bob).isSending, isFalse);
  });

  test('the emoji picker opens and closes', () {
    final container = _container();

    _controller(container, _bob).showEmojiPicker();
    expect(_state(container, _bob).isEmojiPickerVisible, isTrue);

    _controller(container, _bob).hideEmojiPicker();
    expect(_state(container, _bob).isEmojiPickerVisible, isFalse);
  });

  test('sending and the emoji picker change independently', () {
    final container = _container();

    _controller(container, _bob).showEmojiPicker();
    _controller(container, _bob).startSending();
    _controller(container, _bob).hideEmojiPicker();

    expect(
      _state(container, _bob),
      const DraftChatState(isSending: true, isEmojiPickerVisible: false),
    );
  });

  test('each contact has its own draft state', () {
    final container = _container();

    _controller(container, _bob).startSending();
    _controller(container, _alice).showEmojiPicker();

    expect(
      _state(container, _bob),
      const DraftChatState(isSending: true, isEmojiPickerVisible: false),
    );
    expect(
      _state(container, _alice),
      const DraftChatState(isSending: false, isEmojiPickerVisible: true),
    );
  });

  test('a draft nobody watches any more starts idle again', () async {
    final container = ProviderContainer.test(retry: (_, _) => null);
    final subscription = container.listen(
      draftChatControllerProvider(_bob),
      (_, _) {},
    );
    _controller(container, _bob).startSending();

    subscription.close();
    await container.pump();

    expect(_state(container, _bob).isSending, isFalse);
  });
}
