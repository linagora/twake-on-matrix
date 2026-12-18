import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/gif/entities/gif_file.dart';
import 'package:twake_chat/domain/gif/entities/gif_page.dart';
import 'package:twake_chat/domain/gif/sources/gif_source.dart';
import 'package:twake_chat/domain/gif/usecases/get_gif_page_usecase.dart';

class _RecordingGifSource implements GifSource {
  final asked = <String>[];

  @override
  Future<GifPage> trending({String? cursor, required String locale}) async {
    asked.add('trending $cursor $locale');
    return const GifPage(results: []);
  }

  @override
  Future<GifPage> search(
    String query, {
    String? cursor,
    required String locale,
  }) async {
    asked.add('search $query $cursor $locale');
    return const GifPage(results: []);
  }

  @override
  Future<String?> searchPlaceholder() async => null;

  @override
  Future<GifFile> fetchFile(String url) => throw UnimplementedError();
}

void main() {
  late _RecordingGifSource source;
  late GetGifPageUseCase getPage;

  setUp(() {
    source = _RecordingGifSource();
    getPage = GetGifPageUseCase(source);
  });

  test('asks the trending GIFs for a blank query', () async {
    await getPage.execute(query: '  ', cursor: 'p2', locale: 'fr');

    expect(source.asked, ['trending p2 fr']);
  });

  test('searches the trimmed query', () async {
    await getPage.execute(query: ' cat ', locale: 'en');

    expect(source.asked, ['search cat null en']);
  });
}
