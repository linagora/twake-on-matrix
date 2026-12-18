import 'package:twake_chat/domain/private_receipts/sources/private_receipts_source.dart';

class SetPrivateReceiptsUseCase {
  const SetPrivateReceiptsUseCase(this._source);

  final PrivateReceiptsSource _source;

  Future<void> execute({required bool enabled}) =>
      _source.save(enabled: enabled);
}
