import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:twake_chat/data/local/analytics/analytics_device_store_impl.dart';
import 'package:twake_chat/utils/famedlysdk_store.dart';

/// A disk that refuses its writes while [refusing]: `setString` answers false.
class _FlakyDisk extends InMemorySharedPreferencesStore {
  _FlakyDisk() : super.empty();

  bool refusing = false;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      refusing ? false : super.setValue(valueType, key, value);
}

void main() {
  late _FlakyDisk disk;
  late AnalyticsDeviceStoreImpl device;

  setUp(() async {
    disk = _FlakyDisk();
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = disk;
    device = AnalyticsDeviceStoreImpl(Store());
    await device.writeSnapshotWeek('2026-W49');
    disk.refusing = true;
  });

  test('a refused write of the week throws', () async {
    await expectLater(device.writeSnapshotWeek('2026-W50'), throwsException);
  });

  test('after a refused write the former week is read, not the refused '
      'one', () async {
    await expectLater(device.writeSnapshotWeek('2026-W50'), throwsException);

    expect(await device.readSnapshotWeek(), '2026-W49');
  });

  test('a write after a refused one works', () async {
    await expectLater(device.writeSnapshotWeek('2026-W50'), throwsException);
    disk.refusing = false;

    await device.writeSnapshotWeek('2026-W50');

    expect(await device.readSnapshotWeek(), '2026-W50');
  });
}
