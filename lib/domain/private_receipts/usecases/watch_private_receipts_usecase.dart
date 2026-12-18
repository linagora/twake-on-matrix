import 'package:twake_chat/domain/private_receipts/sources/private_receipts_source.dart';

class WatchPrivateReceiptsUseCase {
  const WatchPrivateReceiptsUseCase(this._source);

  final PrivateReceiptsSource _source;

  Stream<bool> execute() => _source.watch();
}
