import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/gif/entities/gif.dart';

part 'gif_picker_state.freezed.dart';

@freezed
abstract class GifPickerState with _$GifPickerState {
  const GifPickerState._();

  const factory GifPickerState({
    @Default('') String query,
    @Default([]) List<Gif> gifs,
    String? next,
    @Default(false) bool isLoading,
    @Default(false) bool hasFailed,
  }) = _GifPickerState;

  bool get canLoadMore => next != null && !isLoading && !hasFailed;
}
