import 'package:twake_chat/domain/gif/entities/gif_file.dart';
import 'package:twake_chat/domain/gif/entities/gif_page.dart';

abstract interface class GifSource {
  Future<String?> searchPlaceholder();

  Future<GifPage> trending({String? cursor, required String locale});

  Future<GifPage> search(
    String query, {
    String? cursor,
    required String locale,
  });

  Future<GifFile> fetchFile(String url);
}
