import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/private_receipts/datasources_impl/private_receipts_source.provider.dart';
import 'package:twake_chat/domain/private_receipts/usecases/set_private_receipts_usecase.dart';

part 'set_private_receipts_usecase.provider.g.dart';

@riverpod
SetPrivateReceiptsUseCase setPrivateReceiptsUseCase(Ref ref) =>
    SetPrivateReceiptsUseCase(ref.watch(privateReceiptsSourceProvider));
