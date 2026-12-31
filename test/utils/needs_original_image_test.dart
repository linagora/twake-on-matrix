import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/utils/needs_original_image.dart';

Uint8List _bytes(List<Object> parts) => Uint8List.fromList([
  for (final part in parts)
    ...part is String ? latin1.encode(part) : part as List<int>,
]);

List<Object> _chunk(String type, int length) => [
  [0, 0, 0, length],
  type,
  List.filled(length + 4, 0),
];

void main() {
  final png = [
    [0x89],
    'PNG\r\n\x1a\n',
    ..._chunk('IHDR', 13),
  ];

  for (final (name, bytes, needsOriginal) in [
    ('a JPEG', _bytes(['\xFF\xD8', List.filled(30, 0)]), false),
    ('a GIF', _bytes(['GIF89a', List.filled(30, 0)]), true),
    ('a plain WebP', _bytes(['RIFF0000WEBPVP8 ', List.filled(9, 0xFF)]), false),
    (
      'an extended WebP without animation or transparency',
      _bytes(['RIFF0000WEBPVP8X0000', List.filled(10, 0)]),
      false,
    ),
    (
      'a transparent WebP',
      _bytes([
        'RIFF0000WEBPVP8X0000',
        [0x10],
        List.filled(9, 0),
      ]),
      true,
    ),
    ('a lossless WebP', _bytes(['RIFF0000WEBPVP8L', List.filled(9, 0)]), true),
    (
      'an animated WebP',
      _bytes([
        'RIFF0000WEBPVP8X0000',
        [0x02],
        List.filled(9, 0),
      ]),
      true,
    ),
    ('a PNG', _bytes([...png, ..._chunk('IDAT', 9)]), false),
    (
      'an animated PNG',
      _bytes([...png, ..._chunk('gAMA', 4), ..._chunk('acTL', 8)]),
      true,
    ),
    ('the first bytes of a PNG', _bytes(png), null),
    ('an unknown format', Uint8List(40), true),
    ('too few bytes', _bytes(['\xFF\xD8']), null),
  ]) {
    test('$name: needs the original is $needsOriginal', () {
      expect(needsOriginalImage(bytes), needsOriginal);
    });
  }
}
