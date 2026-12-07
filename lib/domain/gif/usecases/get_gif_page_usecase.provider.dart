import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/gif/datasources_impl/gif_source.provider.dart';
import 'package:twake_chat/domain/gif/usecases/get_gif_page_usecase.dart';

part 'get_gif_page_usecase.provider.g.dart';

@Riverpod(keepAlive: true)
GetGifPageUseCase? getGifPageUseCase(Ref ref) {
  final source = ref.watch(gifSourceProvider);
  return source == null ? null : GetGifPageUseCase(source);
}
