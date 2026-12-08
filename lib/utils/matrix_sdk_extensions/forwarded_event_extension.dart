import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/forward/policy/forward_mark.dart';

extension ForwardedEventExtension on Event {
  bool get isForwarded => !redacted && const ForwardMark().isOn(content);
}
