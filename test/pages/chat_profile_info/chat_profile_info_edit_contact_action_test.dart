import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_view.dart';

void main() {
  const contactId = '@bob:server';
  const userId = '@robert:server';

  test('edits the contact of the profile first', () {
    final action = ChatProfileInfoView.editContactActionFor(
      contactMatrixId: contactId,
      userId: userId,
    );

    expect(action?.matrixId, contactId);
  });

  test('edits the user of the profile without a contact', () {
    final action = ChatProfileInfoView.editContactActionFor(userId: userId);

    expect(action?.matrixId, userId);
  });

  test('offers no edit without a contact or a user', () {
    expect(ChatProfileInfoView.editContactActionFor(), isNull);
  });
}
