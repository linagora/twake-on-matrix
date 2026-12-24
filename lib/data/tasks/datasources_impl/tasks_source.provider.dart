import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/drive/sources/drive_dio.provider.dart';
import 'package:twake_chat/data/tasks/datasources_impl/tasks_source_impl.dart';
import 'package:twake_chat/domain/tasks/sources/tasks_source.dart';
import 'package:twake_chat/providers/tasks_token_provider.dart';
import 'package:twake_chat/providers/tasks_url_provider.dart';

part 'tasks_source.provider.g.dart';

@Riverpod(keepAlive: true)
TasksSource tasksSource(Ref ref) => TasksSourceImpl(
  dio: ref.watch(driveDioProvider),
  tasksUrl: ref.watch(tasksUrlProvider),
  obtainToken: () => ref.read(tasksTokenProvider.notifier).obtain(),
  forgetToken: () => ref.read(tasksTokenProvider.notifier).forget(),
);
