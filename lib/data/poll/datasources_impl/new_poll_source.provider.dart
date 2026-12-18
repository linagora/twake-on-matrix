import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/poll/datasources_impl/new_poll_source_impl.dart';
import 'package:twake_chat/domain/poll/sources/new_poll_source.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';

part 'new_poll_source.provider.g.dart';

@riverpod
NewPollSource newPollSource(Ref ref) =>
    NewPollSourceImpl(ref.watch(matrixClientProvider));
