import 'package:twake_chat/domain/gif/entities/gif.dart';
import 'package:twake_chat/domain/gif/entities/gif_file.dart';
import 'package:twake_chat/domain/gif/sources/gif_source.dart';

class DownloadGifUseCase {
  const DownloadGifUseCase(this._source);

  final GifSource _source;

  Future<GifFile> execute(Gif gif) => _source.fetchFile(gif.url);
}
