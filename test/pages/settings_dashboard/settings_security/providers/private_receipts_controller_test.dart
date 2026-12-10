import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/private_receipts/datasources_impl/private_receipts_source.provider.dart';
import 'package:twake_chat/domain/private_receipts/exceptions/private_receipts_exception.dart';
import 'package:twake_chat/domain/private_receipts/sources/private_receipts_source.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_security/providers/private_receipts_controller.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_security/states/private_receipts_state.dart';

class _FakeSource implements PrivateReceiptsSource {
  final values = StreamController<bool>();
  final saves = <bool>[];
  Completer<void> saving = Completer();

  @override
  Stream<bool> watch() => values.stream;

  @override
  Future<void> save({required bool enabled}) {
    saves.add(enabled);
    return saving.future;
  }
}

void main() {
  late _FakeSource source;
  late ProviderContainer container;

  setUp(() {
    source = _FakeSource();
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [privateReceiptsSourceProvider.overrideWithValue(source)],
    );
    container.listen(privateReceiptsControllerProvider, (_, _) {});
  });

  PrivateReceiptsState state() =>
      container.read(privateReceiptsControllerProvider);

  PrivateReceiptsController controller() =>
      container.read(privateReceiptsControllerProvider.notifier);

  Future<void> store(_FakeSource source, bool enabled) async {
    source.values.add(enabled);
    await pumpEventQueue();
  }

  test('is unknown until the stored value arrives', () {
    expect(state(), const PrivateReceiptsState());
    expect(state().canChange, isFalse);
  });

  test('follows the stored value', () async {
    await store(source, true);
    expect(state(), const PrivateReceiptsState(enabled: true));

    await store(source, false);
    expect(state(), const PrivateReceiptsState(enabled: false));
    expect(state().canChange, isTrue);
  });

  test('shows the wanted value while saving', () async {
    await store(source, false);

    unawaited(controller().save(enabled: true));

    expect(source.saves, [true]);
    expect(state(), const PrivateReceiptsState(enabled: true, saving: true));
    expect(state().canChange, isFalse);
  });

  test('a saved value stays shown when its echo never arrives', () async {
    await store(source, false);
    final saving = controller().save(enabled: true);

    source.saving.complete();
    await saving;

    expect(state(), const PrivateReceiptsState(enabled: true));
  });

  test('a save while another is pending sends nothing', () async {
    await store(source, false);
    final first = controller().save(enabled: true);

    unawaited(controller().save(enabled: false));

    expect(source.saves, [true]);
    expect(state(), const PrivateReceiptsState(enabled: true, saving: true));
    source.saving.complete();
    await first;
  });

  test('a value synced during a save wins over the saved value', () async {
    await store(source, false);
    final saving = controller().save(enabled: true);

    await store(source, false);
    source.saving.complete();
    await saving;

    expect(state(), const PrivateReceiptsState(enabled: false));
  });

  test('a failed save goes back to the stored value and throws', () async {
    await store(source, false);
    final saving = controller().save(enabled: true);

    source.saving.completeError(const PrivateReceiptsSaveFailed());

    await expectLater(saving, throwsA(isA<PrivateReceiptsSaveFailed>()));
    expect(state(), const PrivateReceiptsState(enabled: false));
  });

  test('another account starts unknown, then shows its own value', () async {
    await store(source, true);
    final second = _FakeSource();

    container.updateOverrides([
      privateReceiptsSourceProvider.overrideWithValue(second),
    ]);
    await container.pump();
    expect(state(), const PrivateReceiptsState());

    await store(second, false);
    expect(state(), const PrivateReceiptsState(enabled: false));
  });

  test('a save finished after an account switch leaves the next account '
      'alone', () async {
    await store(source, false);
    final first = controller().save(enabled: true);
    final second = _FakeSource();
    container.updateOverrides([
      privateReceiptsSourceProvider.overrideWithValue(second),
    ]);
    await container.pump();
    await store(second, false);
    unawaited(controller().save(enabled: true));

    source.saving.complete();
    await first;

    expect(state(), const PrivateReceiptsState(enabled: true, saving: true));
  });
}
