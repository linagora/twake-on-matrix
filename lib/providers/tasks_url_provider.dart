import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/model/extensions/homeserver_summary_extensions.dart';
import 'package:twake_chat/providers/active_homeserver_summary_provider.dart';

part 'tasks_url_provider.g.dart';

@Riverpod(keepAlive: true)
Uri? tasksUrl(Ref ref) =>
    ref.watch(activeHomeserverSummaryProvider).twakeTasksUrl;
