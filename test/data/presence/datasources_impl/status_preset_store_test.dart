import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:twake_chat/data/presence/datasources_impl/status_preset_store.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/domain/presence/exceptions/own_status_exception.dart';

class _FailingDisk extends InMemorySharedPreferencesStore {
  _FailingDisk(this.write, {Map<String, Object> kept = const {}})
    : super.withData(kept);

  final Future<bool> Function() write;

  @override
  Future<bool> setValue(_, _, _) => write();
}

class _UnreadableDisk extends InMemorySharedPreferencesStore {
  _UnreadableDisk() : super.empty();

  @override
  Future<Map<String, Object>> getAll() async => throw Exception('disk gone');
}

void main() {
  const store = StatusPresetStore();
  const alice = StatusPresetOwner('@alice:s');
  const bob = StatusPresetOwner('@bob:s');
  const aliceKey = 'chat.twake.status_preset.@alice:s';

  test('reads Available when nothing is saved', () async {
    SharedPreferences.setMockInitialValues({});

    expect(await store.read(alice), StatusPreset.available);
  });

  test('reads back the preset saved for the same account only', () async {
    SharedPreferences.setMockInitialValues({});

    await store.save(alice, StatusPreset.onHoliday);

    expect(await store.read(alice), StatusPreset.onHoliday);
    expect(await store.read(bob), StatusPreset.available);
  });

  for (final unreadable in <Object>['busy', 3]) {
    test(
      'reads Available and leaves the unreadable value $unreadable',
      () async {
        SharedPreferences.setMockInitialValues({aliceKey: unreadable});

        expect(await store.read(alice), StatusPreset.available);
        final preferences = await SharedPreferences.getInstance();
        expect(preferences.get(aliceKey), unreadable);
      },
    );
  }

  test('reads Available when the disk cannot be read', () async {
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = _UnreadableDisk();
    addTearDown(SharedPreferences.resetStatic);

    expect(await store.read(alice), StatusPreset.available);
  });

  group('a failed save', () {
    final failures = <String, Future<bool> Function()>{
      'refused by the disk': () async => false,
      'thrown by the disk': () async => throw Exception('disk full'),
    };
    for (final MapEntry(key: name, value: write) in failures.entries) {
      test('$name is reported as a save failure', () async {
        SharedPreferences.resetStatic();
        SharedPreferencesStorePlatform.instance = _FailingDisk(write);
        addTearDown(SharedPreferences.resetStatic);

        await expectLater(
          store.save(alice, StatusPreset.away),
          throwsA(isA<OwnStatusSaveException>()),
        );
      });

      for (final kept in [StatusPreset.onHoliday, null]) {
        test('$name leaves ${kept?.name ?? 'nothing'} saved before', () async {
          SharedPreferences.resetStatic();
          SharedPreferencesStorePlatform.instance = _FailingDisk(
            write,
            kept: {if (kept != null) 'flutter.$aliceKey': kept.name},
          );
          addTearDown(SharedPreferences.resetStatic);

          await expectLater(
            store.save(alice, StatusPreset.offline),
            throwsA(isA<OwnStatusSaveException>()),
          );

          expect(await store.read(alice), kept ?? StatusPreset.available);
        });
      }
    }
  });
}
