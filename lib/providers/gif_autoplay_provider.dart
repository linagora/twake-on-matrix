import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/data/gif_autoplay/datasources_impl/gif_autoplay_setting_source.provider.dart';
import 'package:twake_chat/utils/famedlysdk_store.provider.dart';

part 'gif_autoplay_provider.g.dart';

/// Whether GIFs play by themselves for the active account. The device value,
/// from before the choice was shared, only answers for an account with no saved
/// choice: it is never written, or a toggle in one account would change others.
@Riverpod(keepAlive: true)
Stream<bool> gifAutoplay(Ref ref) async* {
  final source = ref.watch(gifAutoplaySettingSourceProvider);
  final store = ref.watch(storeProvider);
  final deviceValue = await store.getItemBool(SettingKeys.gifAutoplay, true);
  yield* source.watch().map((saved) => saved ?? deviceValue);
}
