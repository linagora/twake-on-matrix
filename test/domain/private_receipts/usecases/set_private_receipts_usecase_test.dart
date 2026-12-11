import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/private_receipts/exceptions/private_receipts_exception.dart';
import 'package:twake_chat/domain/private_receipts/sources/private_receipts_source.dart';
import 'package:twake_chat/domain/private_receipts/usecases/set_private_receipts_usecase.dart';

class _Source implements PrivateReceiptsSource {
  final saves = <bool>[];
  PrivateReceiptsException? failure;

  @override
  Stream<bool> watch() => const Stream.empty();

  @override
  Future<void> save({required bool enabled}) async {
    saves.add(enabled);
    final failure = this.failure;
    if (failure != null) throw failure;
  }
}

void main() {
  late _Source source;
  late SetPrivateReceiptsUseCase useCase;

  setUp(() {
    source = _Source();
    useCase = SetPrivateReceiptsUseCase(source);
  });

  for (final enabled in [true, false]) {
    test('saves $enabled', () async {
      await useCase.execute(enabled: enabled);

      expect(source.saves, [enabled]);
    });
  }

  test('a refused save reaches the caller', () async {
    source.failure = const PrivateReceiptsSaveFailed();

    await expectLater(
      useCase.execute(enabled: true),
      throwsA(isA<PrivateReceiptsSaveFailed>()),
    );
  });
}
