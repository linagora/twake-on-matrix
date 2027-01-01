import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/gif_autoplay/datasources_impl/gif_autoplay_setting_source_impl.dart';
import 'package:twake_chat/domain/gif_autoplay/sources/gif_autoplay_setting_source.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'gif_autoplay_setting_source.provider.g.dart';

@Riverpod(keepAlive: true)
GifAutoplaySettingSource gifAutoplaySettingSource(Ref ref) =>
    GifAutoplaySettingSourceImpl(ref.watch(activeMatrixClientProvider));
