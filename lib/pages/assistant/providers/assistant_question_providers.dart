import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'assistant_question_providers.g.dart';

@riverpod
DateTime Function() assistantClock(Ref ref) => DateTime.now;

@riverpod
bool assistantQuestionExpired(Ref ref, DateTime closesAt) {
  final left = closesAt.difference(ref.watch(assistantClockProvider)());
  if (left <= Duration.zero) return true;
  final timer = Timer(left, ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return false;
}
