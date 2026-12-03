import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/gif/entities/gif.dart';

part 'gif_page.freezed.dart';

@freezed
abstract class GifPage with _$GifPage {
  const factory GifPage({required List<Gif> results, String? next}) = _GifPage;
}
