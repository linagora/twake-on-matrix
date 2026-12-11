import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/private_receipts/sources/private_receipts_source.dart';
import 'package:twake_chat/domain/private_receipts/usecases/watch_private_receipts_usecase.dart';

class _Source implements PrivateReceiptsSource {
  @override
  Stream<bool> watch() => Stream.fromIterable([false, true]);

  @override
  Future<void> save({required bool enabled}) async {}
}

void main() {
  test('gives the stored value of the source, then each change', () async {
    final values = await WatchPrivateReceiptsUseCase(
      _Source(),
    ).execute().toList();

    expect(values, [false, true]);
  });
}
