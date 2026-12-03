import 'package:twake_chat/domain/gif/entities/gif_page.dart';
import 'package:twake_chat/domain/gif/sources/gif_source.dart';

class GetGifPageUseCase {
  const GetGifPageUseCase(this._source);

  final GifSource _source;

  Future<GifPage> execute({
    required String query,
    String? cursor,
    required String locale,
  }) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return _source.trending(cursor: cursor, locale: locale);
    }
    return _source.search(trimmed, cursor: cursor, locale: locale);
  }
}
