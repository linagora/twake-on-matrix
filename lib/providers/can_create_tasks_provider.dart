import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:twake_chat/providers/tasks_url_provider.dart';

part 'can_create_tasks_provider.g.dart';

@Riverpod(keepAlive: true)
bool canCreateTasks(Ref ref) =>
    ref.watch(tasksUrlProvider) != null &&
    ref.watch(driveConfigProvider).isEnabled;
