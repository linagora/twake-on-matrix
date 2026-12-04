import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/gif/datasources_impl/gif_source.provider.dart';
import 'package:twake_chat/domain/gif/usecases/get_gif_search_placeholder_usecase.dart';

part 'get_gif_search_placeholder_usecase.provider.g.dart';

@Riverpod(keepAlive: true)
GetGifSearchPlaceholderUseCase? getGifSearchPlaceholderUseCase(Ref ref) {
  final source = ref.watch(gifSourceProvider);
  return source == null ? null : GetGifSearchPlaceholderUseCase(source);
}
