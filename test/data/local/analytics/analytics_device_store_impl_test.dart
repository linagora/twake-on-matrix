import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:twake_chat/data/local/analytics/analytics_device_store_impl.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_service.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/utils/famedlysdk_store.dart';

import '../../../domain/analytics/support/analytics_fakes.dart';

/// A disk that refuses every write: `setString` answers false, as Android does.
class _FullDisk extends InMemorySharedPreferencesStore {
  _FullDisk() : super.empty();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      false;
}

void main() {
  late AnalyticsDeviceStoreImpl device;

  Future<void> useDisk(SharedPreferencesStorePlatform disk) async {
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = disk;
    device = AnalyticsDeviceStoreImpl(Store());
  }

  test('a snapshot week the disk kept is read back', () async {
    await useDisk(InMemorySharedPreferencesStore.empty());

    await device.writeSnapshotWeek('2026-W50');

    expect(await device.readSnapshotWeek(), '2026-W50');
  });

  test('a snapshot week the disk refused is a failed write', () async {
    await useDisk(_FullDisk());

    await expectLater(device.writeSnapshotWeek('2026-W50'), throwsException);
  });

  test('a week the disk could not keep queues no settings_snapshot', () async {
    await useDisk(_FullDisk());
    final sender = FakeSender();
    final onDisk = AnalyticsService(
      consent: FakeConsentStore(
        AnalyticsConsent(granted: true, at: DateTime.utc(2026, 12, 10)),
      ),
      device: device,
      sender: sender,
      now: () => DateTime.utc(2026, 12, 10, 9),
    );
    await onDisk.start();

    await onDisk.trackSettingsSnapshot(
      const DisplayPreferencesState(),
      os: 'android',
      language: 'fr',
    );
    await onDisk.flush();

    expect(sender.batches, isEmpty);
  });
}
