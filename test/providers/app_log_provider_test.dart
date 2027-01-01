import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/providers/app_log_provider.dart';

void main() {
  test('writes an information and a warning with its error', () {
    final events = <LogEvent>[];
    final previous = Logs().onLog;
    Logs().onLog = events.add;
    addTearDown(() => Logs().onLog = previous);
    final container = ProviderContainer.test(retry: (_, _) => null);
    final error = Exception('no answer');

    container.read(appLogProvider)
      ..info('saved')
      ..warning('not moved', error);

    expect(
      [for (final e in events) (e.level, e.title, e.exception)],
      [(Level.info, 'saved', null), (Level.warning, 'not moved', error)],
    );
  });
}
