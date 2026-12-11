import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/private_receipts/datasources_impl/private_receipts_source_impl.dart';
import 'package:twake_chat/domain/private_receipts/sources/private_receipts_source.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'private_receipts_source.provider.g.dart';

@Riverpod(keepAlive: true)
PrivateReceiptsSource privateReceiptsSource(Ref ref) =>
    PrivateReceiptsSourceImpl(ref.watch(activeMatrixClientProvider));
