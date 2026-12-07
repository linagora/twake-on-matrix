import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/gif/usecases/get_gif_search_placeholder_usecase.provider.dart';

part 'gif_search_placeholder_provider.g.dart';

@Riverpod(keepAlive: true)
Future<String?> gifSearchPlaceholder(Ref ref) async =>
    ref.watch(getGifSearchPlaceholderUseCaseProvider)?.execute();
