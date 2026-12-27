import 'dart:convert';
import 'dart:typed_data';

/// Whether an image that starts with [head] may be animated, or null when
/// [head] is too short to tell. An unknown format counts as animated.
bool? isAnimatedImage(Uint8List head) {
  bool has(String text, int offset) {
    final bytes = ascii.encode(text);
    if (head.length < offset + bytes.length) return false;
    for (var i = 0; i < bytes.length; i++) {
      if (head[offset + i] != bytes[i]) return false;
    }
    return true;
  }

  if (head.length < 21) return null;
  if (head[0] == 0xFF && head[1] == 0xD8) return false;
  if (has('RIFF', 0) && has('WEBP', 8)) {
    return has('VP8X', 12) && head[20] & 0x02 != 0;
  }
  if (has('PNG', 1)) {
    // Chunks: length, type, data, checksum. An animated PNG declares it
    // before its first image data.
    final data = ByteData.sublistView(head);
    var offset = 8;
    while (head.length >= offset + 8) {
      if (has('acTL', offset + 4)) return true;
      if (has('IDAT', offset + 4)) return false;
      offset += 12 + data.getUint32(offset);
    }
    return null;
  }
  return true;
}
