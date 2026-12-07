import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/gif/datasources_impl/gif_source.provider.dart';
import 'package:twake_chat/domain/gif/usecases/download_gif_usecase.dart';

part 'download_gif_usecase.provider.g.dart';

@Riverpod(keepAlive: true)
DownloadGifUseCase? downloadGifUseCase(Ref ref) {
  final source = ref.watch(gifSourceProvider);
  return source == null ? null : DownloadGifUseCase(source);
}
