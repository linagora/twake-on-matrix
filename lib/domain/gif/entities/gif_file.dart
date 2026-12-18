import 'dart:typed_data';

import 'package:freezed_annotation/freezed_annotation.dart';

part 'gif_file.freezed.dart';

@freezed
abstract class GifFile with _$GifFile {
  const factory GifFile({required Uint8List bytes, required String mimeType}) =
      _GifFile;
}
