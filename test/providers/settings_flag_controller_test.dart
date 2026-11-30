import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/providers/settings_flag_controller.dart';
import 'package:twake_chat/utils/famedlysdk_store.dart';
import 'package:twake_chat/utils/famedlysdk_store.provider.dart';

class _GatedStore extends Store {
  final gates = <Completer<void>>[];

  @override
  Future<void> setItemBool(String key, bool value) async {
    final gate = Completer<void>();
    gates.add(gate);
    await gate.future;
    await super.setItemBool(key, value);
  }
}

class _FailingStore extends Store {
  @override
  Future<void> setItemBool(String key, bool value) async =>
      throw Exception('disk full');
}

class _UnreadableStore extends _FailingStore {
  @override
  Future<bool> getItemBool(String key, [bool? defaultValue]) async =>
      throw Exception('unreadable');
}

void main() {
  const key = 'chat.test.setting';

  ProviderContainer containerWith([Store? store]) {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [storeProvider.overrideWithValue(store ?? Store())],
    );
    container.listen(settingsFlagControllerProvider(key, false), (_, _) {});
    return container;
  }

  Future<bool> stored() async =>
      (await SharedPreferences.getInstance()).getBool(key)!;

  group('SettingsFlagController', () {
    test('build_whenValueIsStored_readsIt', () async {
      SharedPreferences.setMockInitialValues({key: true});
      final container = containerWith();

      final value = await container.read(
        settingsFlagControllerProvider(key, false).future,
      );

      expect(value, isTrue);
    });

    test('build_whenNothingIsStored_usesTheDefaultValue', () async {
      SharedPreferences.setMockInitialValues({});
      final container = containerWith();

      expect(
        await container.read(settingsFlagControllerProvider(key, false).future),
        isFalse,
      );
      expect(
        await container.read(settingsFlagControllerProvider(key, true).future),
        isTrue,
      );
    });

    for (final (name, makeStore, initial, expected) in [
      ('set_always_writesTheStoreAndUpdatesTheState', Store.new, false, true),
      (
        'set_whenTheWriteFails_restoresThePreviousValue',
        _FailingStore.new,
        true,
        true,
      ),
    ]) {
      test(name, () async {
        SharedPreferences.setMockInitialValues({key: initial});
        final container = containerWith(makeStore());
        final provider = settingsFlagControllerProvider(key, false);
        await container.read(provider.future);

        final kept = await container.read(provider.notifier).set(!initial);

        expect((kept, container.read(provider).value), (expected, expected));
        expect(await stored(), expected);
      });
    }

    test('set_whenCalledBeforeTheStoredValueIsRead_keepsTheNewValue', () async {
      SharedPreferences.setMockInitialValues({key: true});
      final container = containerWith();
      final provider = settingsFlagControllerProvider(key, false);

      await container.read(provider.notifier).set(false);

      expect(container.read(provider).value, isFalse);
      expect(await stored(), isFalse);
    });

    test('set_whenCalledTwiceQuickly_endsWithTheLastValue', () async {
      SharedPreferences.setMockInitialValues({});
      final store = _GatedStore();
      final container = containerWith(store);
      final provider = settingsFlagControllerProvider(key, false);
      await container.read(provider.future);
      final notifier = container.read(provider.notifier);

      final first = notifier.set(true);
      final second = notifier.set(false);
      await pumpEventQueue();
      expect(store.gates, hasLength(1));
      store.gates.single.complete();
      await first;
      await pumpEventQueue();
      expect(store.gates, hasLength(2));
      store.gates.last.complete();
      await second;

      expect(container.read(provider).value, isFalse);
      expect(await stored(), isFalse);
    });

    test(
      'set_whenTheValueCouldNotBeReadAndTheWriteFails_fallsBackToTheDefault',
      () async {
        final container = containerWith(_UnreadableStore());
        final provider = settingsFlagControllerProvider(key, false);
        await expectLater(container.read(provider.future), throwsException);

        await container.read(provider.notifier).set(true);

        expect(container.read(provider).value, isFalse);
      },
    );

    test('set_whenDisposedDuringTheWrite_stillStoresTheValue', () async {
      SharedPreferences.setMockInitialValues({});
      final store = _GatedStore();
      final container = containerWith(store);
      final provider = settingsFlagControllerProvider(key, false);
      await container.read(provider.future);

      final write = container.read(provider.notifier).set(true);
      await pumpEventQueue();
      container.dispose();
      store.gates.single.complete();
      await write;

      expect(await stored(), isTrue);
    });

    test(
      'set_whenCalledTwiceAndDisposedDuringTheFirstWrite_storesTheLastValue',
      () async {
        SharedPreferences.setMockInitialValues({});
        final store = _GatedStore();
        final container = containerWith(store);
        final provider = settingsFlagControllerProvider(key, false);
        await container.read(provider.future);
        final notifier = container.read(provider.notifier);

        final first = notifier.set(true);
        final second = notifier.set(false);
        await pumpEventQueue();
        container.dispose();
        store.gates.single.complete();
        await first;
        await pumpEventQueue();
        store.gates.last.complete();
        await second;

        expect(await stored(), isFalse);
      },
    );
  });
}
