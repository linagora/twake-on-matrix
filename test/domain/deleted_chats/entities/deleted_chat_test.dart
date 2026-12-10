import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/deleted_chats/entities/deleted_chat.dart';

void main() {
  const deleted = DeletedChat(beforeTs: 1000);

  DateTime at(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

  test('hides what was sent up to the deletion', () {
    expect(deleted.hides(at(999)), isTrue);
    expect(deleted.hides(at(1000)), isTrue);
  });

  test('keeps what was sent after the deletion', () {
    expect(deleted.hides(at(1001)), isFalse);
  });
}
