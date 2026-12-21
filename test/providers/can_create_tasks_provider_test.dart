import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/drive/entities/drive_config.dart';
import 'package:twake_chat/providers/can_create_tasks_provider.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:twake_chat/providers/tasks_url_provider.dart';

void main() {
  bool canCreate({required bool hasTasks, required bool hasSso}) =>
      ProviderContainer.test(
        overrides: [
          tasksUrlProvider.overrideWithValue(
            hasTasks ? Uri.parse('https://tasks.example.com') : null,
          ),
          driveConfigProvider.overrideWithValue(
            DriveConfig(
              ssoUrl: hasSso ? 'https://sso.example.com' : '',
              ssoClientId: 'chat',
            ),
          ),
        ],
      ).read(canCreateTasksProvider);

  test('needs both Tasks and the Twake sign-in', () {
    expect(canCreate(hasTasks: true, hasSso: true), isTrue);
    expect(canCreate(hasTasks: false, hasSso: true), isFalse);
    expect(canCreate(hasTasks: true, hasSso: false), isFalse);
  });
}
