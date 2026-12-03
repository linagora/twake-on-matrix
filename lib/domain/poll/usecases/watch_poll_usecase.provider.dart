import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/poll/datasources_impl/poll_source.provider.dart';
import 'package:twake_chat/domain/poll/policy/poll_tally.dart';
import 'package:twake_chat/domain/poll/usecases/watch_poll_usecase.dart';

part 'watch_poll_usecase.provider.g.dart';

@riverpod
WatchPollUseCase watchPollUseCase(Ref ref) => WatchPollUseCase(
  source: ref.watch(pollSourceProvider),
  tally: const PollTally(),
);
