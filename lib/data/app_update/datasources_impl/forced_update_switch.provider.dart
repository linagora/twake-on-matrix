import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/app_update/datasources_impl/forced_update_switch.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'forced_update_switch.provider.g.dart';

@Riverpod(keepAlive: true)
ForcedUpdateSwitch forcedUpdateSwitch(Ref ref) =>
    ForcedUpdateSwitch(() => ref.read(activeMatrixClientProvider));
