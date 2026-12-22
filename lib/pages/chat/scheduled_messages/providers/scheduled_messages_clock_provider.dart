import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'scheduled_messages_clock_provider.g.dart';

@riverpod
DateTime Function() scheduledMessagesClock(Ref ref) => DateTime.now;
