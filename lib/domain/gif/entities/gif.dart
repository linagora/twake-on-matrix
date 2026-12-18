import 'package:freezed_annotation/freezed_annotation.dart';

part 'gif.freezed.dart';

@freezed
abstract class Gif with _$Gif {
  const factory Gif({
    required String id,
    required String title,
    required String previewUrl,
    required String url,
    required int width,
    required int height,
    int? bytes,
  }) = _Gif;
}
