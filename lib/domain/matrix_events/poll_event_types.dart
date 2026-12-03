import 'package:matrix/matrix.dart';

abstract final class PollEventTypes {
  static const String start = PollEventContent.startType;
  static const String stableStart = 'm.poll.start';
  static const String response = PollEventContent.responseType;
  static const String stableResponse = 'm.poll.response';
  static const String end = PollEventContent.endType;
  static const String stableEnd = 'm.poll.end';

  static const Set<String> starts = {start, stableStart};
  static const Set<String> responses = {response, stableResponse};
  static const Set<String> ends = {end, stableEnd};
}
