import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/gif/datasources_impl/gif_source.provider.dart';
import 'package:twake_chat/domain/gif/entities/gif_file.dart';
import 'package:twake_chat/domain/gif/entities/gif_page.dart';
import 'package:twake_chat/domain/gif/sources/gif_source.dart';
import 'package:twake_chat/pages/gif_picker/providers/gif_search_placeholder_provider.dart';

class _CountingGifSource implements GifSource {
  int placeholderCalls = 0;

  @override
  Future<String?> searchPlaceholder() async {
    placeholderCalls++;
    return null;
  }

  @override
  Future<GifPage> trending({String? cursor, required String locale}) =>
      throw UnimplementedError();

  @override
  Future<GifPage> search(
    String query, {
    String? cursor,
    required String locale,
  }) => throw UnimplementedError();

  @override
  Future<GifFile> fetchFile(String url) => throw UnimplementedError();
}

void main() {
  test('asks the GIF service once even when it has no GIFs', () async {
    final source = _CountingGifSource();
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [gifSourceProvider.overrideWithValue(source)],
    );

    expect(await container.read(gifSearchPlaceholderProvider.future), isNull);
    await pumpEventQueue();
    expect(await container.read(gifSearchPlaceholderProvider.future), isNull);

    expect(source.placeholderCalls, 1);
  });
}
