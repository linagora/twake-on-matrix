import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/poll/datasources_impl/new_poll_source.provider.dart';
import 'package:twake_chat/domain/poll/policy/new_poll_rules.dart';
import 'package:twake_chat/domain/poll/usecases/start_poll_usecase.dart';

part 'start_poll_usecase.provider.g.dart';

@riverpod
StartPollUseCase startPollUseCase(Ref ref) => StartPollUseCase(
  source: ref.watch(newPollSourceProvider),
  rules: const NewPollRules(),
);
