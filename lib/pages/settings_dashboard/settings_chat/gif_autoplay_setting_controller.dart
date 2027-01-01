import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/gif_autoplay/datasources_impl/gif_autoplay_setting_source.provider.dart';
import 'package:twake_chat/providers/gif_autoplay_provider.dart';

part 'gif_autoplay_setting_controller.g.dart';

typedef GifAutoplayWanted = ({bool enabled, bool saving});

/// The value the user just asked for, null once the account data has it.
@riverpod
class GifAutoplaySettingController extends _$GifAutoplaySettingController {
  @override
  GifAutoplayWanted? build() {
    // Another account must not show the value wanted for the previous one.
    ref.watch(gifAutoplaySettingSourceProvider);
    ref.listen<bool?>(gifAutoplayProvider.select((enabled) => enabled.value), (
      _,
      stored,
    ) {
      final wanted = state;
      if (stored == null || wanted == null) return;
      if (stored == wanted.enabled || !wanted.saving) state = null;
    });
    return null;
  }

  Future<void> save({required bool enabled}) async {
    final source = ref.read(gifAutoplaySettingSourceProvider);
    final wanted = (enabled: enabled, saving: true);
    state = wanted;
    try {
      await source.save(enabled: enabled);
      if (ref.mounted && state == wanted) {
        state = (enabled: enabled, saving: false);
      }
    } on Exception {
      if (ref.mounted && state == wanted) state = null;
      rethrow;
    }
  }
}
