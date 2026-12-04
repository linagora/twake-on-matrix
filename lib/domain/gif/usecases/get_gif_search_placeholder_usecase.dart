import 'package:twake_chat/domain/gif/sources/gif_source.dart';

class GetGifSearchPlaceholderUseCase {
  const GetGifSearchPlaceholderUseCase(this._source);

  final GifSource _source;

  Future<String?> execute() => _source.searchPlaceholder();
}
