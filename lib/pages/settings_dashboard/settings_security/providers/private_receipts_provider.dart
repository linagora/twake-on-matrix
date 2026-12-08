import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/private_receipts/datasources_impl/private_receipts_source.provider.dart';

part 'private_receipts_provider.g.dart';

@riverpod
Stream<bool> privateReceipts(Ref ref) =>
    ref.watch(privateReceiptsSourceProvider).watch();

@riverpod
class PrivateReceiptsSaving extends _$PrivateReceiptsSaving {
  @override
  bool? build() {
    ref.watch(privateReceiptsSourceProvider);
    return null;
  }

  Future<void> save({required bool enabled}) async {
    final source = ref.read(privateReceiptsSourceProvider);
    state = enabled;
    try {
      await source.save(enabled: enabled);
    } finally {
      if (ref.mounted &&
          identical(source, ref.read(privateReceiptsSourceProvider))) {
        state = null;
      }
    }
  }
}
