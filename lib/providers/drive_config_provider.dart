import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/drive/entities/drive_config.dart';
import 'package:twake_chat/domain/model/extensions/homeserver_summary_extensions.dart';
import 'package:twake_chat/providers/active_homeserver_summary_provider.dart';

part 'drive_config_provider.g.dart';

@Riverpod(keepAlive: true)
DriveConfig driveConfig(Ref ref) =>
    ref.watch(activeHomeserverSummaryProvider).twakeDriveConfig;
