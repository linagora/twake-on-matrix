import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/presence/repositories/own_status_repository_impl.provider.dart';
import 'package:twake_chat/domain/presence/usecases/load_own_status_usecase.dart';
import 'package:twake_chat/domain/presence/usecases/save_own_status_usecase.dart';

part 'own_status_providers.g.dart';

@Riverpod(keepAlive: true)
Raw<Stream<void>> ownStatusChanges(Ref ref, String userId) {
  final changes = StreamController<void>.broadcast();
  final source = ref
      .watch(ownStatusRepositoryProvider(userId))
      .watchChanges()
      .listen(changes.add, onError: changes.addError);
  ref.onDispose(() {
    unawaited(source.cancel());
    unawaited(changes.close());
  });
  return changes.stream;
}

@Riverpod(keepAlive: true)
LoadOwnStatusUseCase loadOwnStatusUseCase(Ref ref, String userId) =>
    LoadOwnStatusUseCase(ref.watch(ownStatusRepositoryProvider(userId)));

@Riverpod(keepAlive: true)
SaveOwnStatusUseCase saveOwnStatusUseCase(Ref ref, String userId) =>
    SaveOwnStatusUseCase(ref.watch(ownStatusRepositoryProvider(userId)));
