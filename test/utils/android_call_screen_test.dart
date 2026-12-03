import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/utils/android_call_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('showWhenLocked_withNoActivity_completes', () async {
    // Act
    final shown = AndroidCallScreen.showWhenLocked(isShown: true);

    // Assert
    await expectLater(shown, completes);
  });
}
