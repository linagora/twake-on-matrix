import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/gif/entities/gif.dart';
import 'package:twake_chat/domain/gif/entities/gif_page.dart';
import 'package:twake_chat/domain/gif/exceptions/gif_exception.dart';
import 'package:twake_chat/domain/gif/usecases/get_gif_page_usecase.dart';
import 'package:twake_chat/domain/gif/usecases/get_gif_page_usecase.provider.dart';
import 'package:twake_chat/pages/gif_picker/states/gif_picker_state.dart';

part 'gif_picker_controller.g.dart';

@riverpod
class GifPickerController extends _$GifPickerController {
  static const searchDelay = Duration(milliseconds: 300);

  Timer? _searchTimer;
  int _ticket = 0;

  @override
  GifPickerState build(String locale) {
    final getPage = ref.watch(getGifPageUseCaseProvider);
    ref.onDispose(() => _searchTimer?.cancel());
    if (getPage == null) return const GifPickerState(hasFailed: true);
    unawaited(_fetch(getPage, ++_ticket, query: ''));
    return const GifPickerState(isLoading: true);
  }

  void onQueryChanged(String text) {
    _searchTimer?.cancel();
    _searchTimer = Timer(searchDelay, () => _searchFor(text.trim()));
  }

  void retry() {
    _searchTimer?.cancel();
    if (state.gifs.isEmpty) return _searchFor(state.query);
    state = state.copyWith(hasFailed: false);
    loadMore();
  }

  void loadMore() {
    final getPage = ref.read(getGifPageUseCaseProvider);
    if (getPage == null || !state.canLoadMore) return;
    state = state.copyWith(isLoading: true);
    unawaited(_fetch(getPage, _ticket, query: state.query, cursor: state.next));
  }

  void _searchFor(String query) {
    final getPage = ref.read(getGifPageUseCaseProvider);
    if (getPage == null) return;
    if (query == state.query && !state.hasFailed) return;
    state = GifPickerState(query: query, isLoading: true);
    unawaited(_fetch(getPage, ++_ticket, query: query));
  }

  Future<void> _fetch(
    GetGifPageUseCase getPage,
    int ticket, {
    required String query,
    String? cursor,
  }) async {
    try {
      final page = await getPage.execute(
        query: query,
        cursor: cursor,
        locale: locale,
      );
      if (!ref.mounted || ticket != _ticket) return;
      state = GifPickerState(
        query: query,
        gifs: cursor == null ? page.results : _appended(page),
        next: page.next,
      );
    } on GifException {
      if (!ref.mounted || ticket != _ticket) return;
      state = state.copyWith(isLoading: false, hasFailed: true);
    }
  }

  List<Gif> _appended(GifPage page) {
    final shown = {for (final gif in state.gifs) gif.id};
    return [...state.gifs, ...page.results.where((gif) => shown.add(gif.id))];
  }
}
