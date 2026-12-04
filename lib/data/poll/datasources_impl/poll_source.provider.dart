import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/poll/datasources_impl/poll_source_impl.dart';
import 'package:twake_chat/domain/poll/sources/poll_source.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';

part 'poll_source.provider.g.dart';

@riverpod
PollSource pollSource(Ref ref) =>
    PollSourceImpl(ref.watch(matrixClientProvider));
