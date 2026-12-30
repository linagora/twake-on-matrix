import 'dart:async';

import 'package:rxdart/rxdart.dart';
import 'package:twake_chat/domain/gif_autoplay/exceptions/gif_autoplay_exception.dart';
import 'package:twake_chat/domain/gif_autoplay/sources/gif_autoplay_setting_source.dart';

/// An account whose saved choice is [saved]; a save is not echoed by itself.
class FakeGifAutoplaySettingSource implements GifAutoplaySettingSource {
  FakeGifAutoplaySettingSource([bool? saved])
    : saved = BehaviorSubject.seeded(saved);

  final BehaviorSubject<bool?> saved;
  final saves = <bool>[];
  bool fails = false;
  Completer<void>? held;

  @override
  Stream<bool?> watch() => saved.stream;

  @override
  Future<void> save({required bool enabled}) async {
    await held?.future;
    if (fails) throw const GifAutoplaySaveFailed();
    saves.add(enabled);
  }
}
