import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/utils/android_call_screen.dart';

const _channel = MethodChannel('app.twake.android.chat/call_screen');

List<Object?> _recordShowWhenLocked() {
  final shown = <Object?>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
        if (call.method == 'showWhenLocked') shown.add(call.arguments);
        return null;
      });
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null),
  );
  return shown;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => AndroidCallScreen.canShowOverLock = true);
  tearDown(() => AndroidCallScreen.canShowOverLock = false);

  test('showWhenLocked_withNoActivity_completes', () async {
    // Act
    final shown = AndroidCallScreen.showWhenLocked(isShown: true);

    // Assert
    await expectLater(shown, completes);
  });

  test(
    'releaseOverLock_whileAnotherRingScreenHolds_staysOverTheLock',
    () async {
      // Arrange
      final shown = _recordShowWhenLocked();
      await AndroidCallScreen.holdOverLock();
      await AndroidCallScreen.holdOverLock();

      // Act
      await AndroidCallScreen.releaseOverLock();

      // Assert
      expect(shown, [true, true]);

      // Act
      await AndroidCallScreen.releaseOverLock();

      // Assert
      expect(shown, [true, true, false]);
    },
  );

  test('holdOverLock_offAndroid_doesNothing', () async {
    // Arrange
    final shown = _recordShowWhenLocked();
    AndroidCallScreen.canShowOverLock = false;

    // Act
    await AndroidCallScreen.holdOverLock();
    await AndroidCallScreen.releaseOverLock();

    // Assert
    expect(shown, isEmpty);
  });

  test('releaseOverLock_withNoneHeld_doesNothing', () async {
    // Arrange
    final shown = _recordShowWhenLocked();

    // Act
    await AndroidCallScreen.releaseOverLock();

    // Assert
    expect(shown, isEmpty);
  });
}
