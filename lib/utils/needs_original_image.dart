import 'dart:convert';

import 'package:flutter/foundation.dart';

const _shortestTell = 21;

/// Whether a thumbnail of the image that starts with [head] could lose its
/// animation or its transparency, or null when [head] is too short to tell.
/// An unknown format needs its original.
bool? needsOriginalImage(Uint8List head) {
  if (head.length < _shortestTell) return null;
  if (_has(head, const [0xFF, 0xD8], 0)) return false;
  if (_hasText(head, 'RIFF', 0) && _hasText(head, 'WEBP', 8)) {
    return _webpNeedsOriginal(head);
  }
  if (_hasText(head, 'PNG', 1)) return _isAnimatedPng(head);
  return true;
}

/// Synapse makes JPEG thumbnails of WebP images: the transparency is lost.
bool _webpNeedsOriginal(Uint8List head) {
  const animation = 0x02;
  const alpha = 0x10;
  return _hasText(head, 'VP8L', 12) ||
      _hasText(head, 'VP8X', 12) && head[20] & (animation | alpha) != 0;
}

/// Chunks: length, type, data, checksum. An animated PNG declares it before
/// its first image data.
bool? _isAnimatedPng(Uint8List head) {
  final data = ByteData.sublistView(head);
  for (
    var offset = 8;
    head.length >= offset + 8;
    offset += 12 + data.getUint32(offset)
  ) {
    if (_hasText(head, 'acTL', offset + 4)) return true;
    if (_hasText(head, 'IDAT', offset + 4)) return false;
  }
  return null;
}

bool _hasText(Uint8List bytes, String text, int offset) =>
    _has(bytes, ascii.encode(text), offset);

bool _has(Uint8List bytes, List<int> expected, int offset) =>
    bytes.length >= offset + expected.length &&
    listEquals(bytes.sublist(offset, offset + expected.length), expected);
