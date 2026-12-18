import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/gif/datasources_impl/gif_page_parser.dart';
import 'package:twake_chat/domain/gif/entities/gif.dart';

void main() {
  const parser = GifPageParser();
  final baseUrl = Uri.parse('https://proxy.example.com/');

  Map<String, Object?> media(
    String size,
    String format, {
    String? url,
    int? width,
    int? height,
    int? bytes,
  }) => {
    'size': size,
    'format': format,
    'url': url ?? 'https://proxy.example.com/m/$size.$format',
    'width': ?width,
    'height': ?height,
    'bytes': ?bytes,
  };

  Map<String, Object?> result(String id, List<Object?> items) => {
    'id': id,
    'media': items,
  };

  group('GifPageParser.parse', () {
    test('sends the small GIF and previews the lightest wide animation', () {
      final page = parser.parse({
        'results': [
          {
            ...result('cat', [
              media('xs', 'webp', width: 200, bytes: 10),
              media('sm', 'webp', width: 300, bytes: 900),
              media('md', 'webp', width: 480, bytes: 400),
              media('sm', 'gif', width: 300, height: 200, bytes: 800),
              media('md', 'gif', width: 480, height: 320, bytes: 2000),
            ]),
            'title': 'Cat',
          },
        ],
        'next': 'page-2',
      }, baseUrl);

      expect(
        page?.results.single,
        const Gif(
          id: 'cat',
          title: 'Cat',
          previewUrl: 'https://proxy.example.com/m/md.webp',
          url: 'https://proxy.example.com/m/sm.gif',
          width: 300,
          height: 200,
          bytes: 800,
        ),
      );
      expect(page?.next, 'page-2');
    });

    test('previews the first animation when sizes are not all known', () {
      final page = parser.parse({
        'results': [
          result('cat', [
            media('sm', 'webp', width: 300),
            media('md', 'gif', width: 480, bytes: 10),
          ]),
        ],
      }, baseUrl);

      expect(
        page?.results.single.previewUrl,
        'https://proxy.example.com/m/sm.webp',
      );
    });

    test('previews an animation rather than a still image', () {
      final page = parser.parse({
        'results': [
          result('cat', [
            media('sm', 'jpg', width: 300),
            media('md', 'webp', width: 480),
          ]),
        ],
      }, baseUrl);

      expect(
        page?.results.single.previewUrl,
        'https://proxy.example.com/m/md.webp',
      );
      expect(page?.results.single.url, 'https://proxy.example.com/m/md.webp');
    });

    test('resolves relative media against the proxy', () {
      final page = parser.parse({
        'results': [
          result('cat', [media('sm', 'gif', url: '/v1/gif/media/cat.gif')]),
        ],
      }, baseUrl);

      expect(
        page?.results.single.url,
        'https://proxy.example.com/v1/gif/media/cat.gif',
      );
    });

    test('drops media served outside the proxy', () {
      final page = parser.parse({
        'results': [
          result('elsewhere', [
            media('sm', 'gif', url: 'https://static.klipy.com/cat.gif'),
          ]),
          result('cat', [media('sm', 'gif')]),
        ],
      }, baseUrl);

      expect(page?.results.map((gif) => gif.id), ['cat']);
    });

    test('skips results without an id, media or a sendable format', () {
      final page = parser.parse({
        'results': [
          {
            'media': [media('sm', 'gif')],
          },
          {'id': 'no-media'},
          result('video-only', [media('sm', 'mp4')]),
          'not-a-result',
          result('cat', [media('sm', 'gif'), 'not-a-media']),
        ],
      }, baseUrl);

      expect(page?.results.map((gif) => gif.id), ['cat']);
      expect(page?.results.single.title, '');
      expect(page?.results.single.width, 0);
      expect(page?.results.single.bytes, isNull);
      expect(page?.next, isNull);
    });

    test('returns null when the body is not a page', () {
      expect(parser.parse({'data': []}, baseUrl), isNull);
      expect(parser.parse('oops', baseUrl), isNull);
      expect(parser.parse(null, baseUrl), isNull);
    });
  });
}
