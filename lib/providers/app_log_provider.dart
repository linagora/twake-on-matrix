import 'package:matrix/matrix.dart' show Logs;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_log_provider.g.dart';

typedef AppLog = ({
  void Function(String what) info,
  void Function(String what, Object error) warning,
});

@Riverpod(keepAlive: true)
AppLog appLog(Ref ref) => (
  info: (what) => Logs().i(what),
  warning: (what, error) => Logs().w(what, error),
);
