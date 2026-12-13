import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant/models/question_message_reader.dart';

part 'question_message_reader.provider.g.dart';

@riverpod
QuestionMessageReader questionMessageReader(Ref ref) =>
    const QuestionMessageReader();
