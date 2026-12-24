import 'package:twake_chat/domain/tasks/entities/task_link.dart';

class TaskLinkPolicy {
  const TaskLinkPolicy();

  static const maxCards = 3;

  static final _webLink = RegExp(r'https://[^\s<>()]+', caseSensitive: false);
  static final _trailingPunctuation = RegExp(r'''[.,;:!?'"\]]+$''');

  bool hasTaskShape(String? url) => _parse(url ?? '') != null;

  bool mentionsTask(String text) => _candidatesIn(text).isNotEmpty;

  List<TaskLink> linksIn(String text, {required Uri tasksUrl}) {
    final found = <(String, String), TaskLink>{};
    for (final link in _candidatesIn(text)) {
      if (link.url.origin != tasksUrl.origin) continue;
      found.putIfAbsent((link.boardId, link.taskKey), () => link);
    }
    return found.values.take(maxCards).toList();
  }

  Iterable<TaskLink> _candidatesIn(String text) => _webLink
      .allMatches(text)
      .map((match) => match[0]!.replaceFirst(_trailingPunctuation, ''))
      .map(_parse)
      .nonNulls;

  TaskLink? _parse(String link) {
    final url = Uri.tryParse(link);
    if (url == null || !url.isScheme('https') || url.host.isEmpty) return null;
    try {
      final path = url.pathSegments;
      final taskKey = url.queryParameters['task'] ?? '';
      if (path.length != 2 || path.first != 'boards') return null;
      if (path.last.isEmpty || taskKey.isEmpty) return null;
      return TaskLink(boardId: path.last, taskKey: taskKey, url: url);
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }
}
