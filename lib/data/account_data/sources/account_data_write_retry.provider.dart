import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/account_data/sources/account_data_write_retry.dart';

part 'account_data_write_retry.provider.g.dart';

@Riverpod(keepAlive: true)
AccountDataWriteRetry accountDataWriteRetry(Ref ref) => AccountDataWriteRetry();
