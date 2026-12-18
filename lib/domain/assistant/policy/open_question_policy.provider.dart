import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/assistant/policy/open_question_policy.dart';

part 'open_question_policy.provider.g.dart';

@riverpod
OpenQuestionPolicy openQuestionPolicy(Ref ref) => const OpenQuestionPolicy();
