import 'package:twake_chat/domain/gif/entities/gif.dart';
import 'package:twake_chat/domain/gif/entities/gif_page.dart';

class GifPageParser {
  const GifPageParser();

  static const _previewMinWidth = 280;
  static const _previewSizes = ['sm', 'xs', 'md', 'hd'];
  static const _previewFormats = ['webp', 'gif'];
  static const _fileFormats = ['gif', 'webp'];
  static const _fileSizes = ['sm', 'md', 'hd', 'xs'];

  GifPage? parse(Object? body, Uri baseUrl) {
    if (body case {'results': final List<Object?> items}) {
      return GifPage(
        results: [
          for (final item in items)
            if (_gifOf(item, baseUrl) case final Gif gif) gif,
        ],
        next: body['next'] is String ? body['next'] as String : null,
      );
    }
    return null;
  }

  Gif? _gifOf(Object? item, Uri baseUrl) {
    if (item case {'id': final String id, 'media': final List<Object?> all}) {
      final media = [
        for (final entry in all)
          if (_mediaOf(entry, baseUrl) case final _Media media) media,
      ];
      final preview = _previewOf(media);
      final file = _fileOf(media);
      if (preview == null || file == null) return null;
      return Gif(
        id: id,
        title: item['title'] is String ? item['title'] as String : '',
        previewUrl: preview.url,
        url: file.url,
        width: file.width ?? 0,
        height: file.height ?? 0,
        bytes: file.bytes,
      );
    }
    return null;
  }

  _Media? _mediaOf(Object? entry, Uri baseUrl) {
    if (entry case {
      'size': final String size,
      'format': final String format,
      'url': final String url,
    }) {
      final resolved = baseUrl.resolve(url);
      if (resolved.origin != baseUrl.origin) return null;
      return _Media(
        size: size,
        format: format,
        url: resolved.toString(),
        width: entry['width'] is int ? entry['width'] as int : null,
        height: entry['height'] is int ? entry['height'] as int : null,
        bytes: entry['bytes'] is int ? entry['bytes'] as int : null,
      );
    }
    return null;
  }

  _Media? _previewOf(List<_Media> media) {
    final candidates = [
      for (final size in _previewSizes)
        for (final format in _previewFormats)
          ...media.where((m) => m.size == size && m.format == format),
    ];
    if (candidates.isEmpty) return null;
    final wide = candidates
        .where((m) => (m.width ?? 0) >= _previewMinWidth)
        .toList();
    if (wide.isEmpty || wide.any((m) => m.bytes == null)) {
      return candidates.first;
    }
    return wide.reduce((best, m) => m.bytes! < best.bytes! ? m : best);
  }

  _Media? _fileOf(List<_Media> media) => [
    for (final format in _fileFormats)
      for (final size in _fileSizes)
        ...media.where((m) => m.size == size && m.format == format),
  ].firstOrNull;
}

class _Media {
  const _Media({
    required this.size,
    required this.format,
    required this.url,
    this.width,
    this.height,
    this.bytes,
  });

  final String size;
  final String format;
  final String url;
  final int? width;
  final int? height;
  final int? bytes;
}
