import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/local/personalization/display_preferences_repository.dart';
import 'package:twake_chat/data/local/personalization/display_preferences_repository.provider.dart';
import 'package:twake_chat/domain/analytics/display_settings_analytics.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/domain/personalization/chat_list_search_style.dart';
import 'package:twake_chat/domain/analytics/analytics_tracker.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/analytics/analytics_providers.dart';

part 'display_preferences_controller.g.dart';

typedef _Change =
    DisplayPreferencesState Function(DisplayPreferencesState preferences);
typedef _Value = String Function(DisplayPreferencesState preferences);

/// The display choices of this device, kept by [DisplayPreferencesRepository].
/// A choice shows at once and is saved; one made before the storage has
/// answered is applied once it has, so it wins over what it held.
@Riverpod(keepAlive: true)
class DisplayPreferencesController extends _$DisplayPreferencesController {
  DisplayPreferencesRepository get _repository =>
      ref.read(displayPreferencesRepositoryProvider);

  @override
  Future<DisplayPreferencesState> build() async {
    try {
      return await _repository.load();
    } on Exception catch (exception, stackTrace) {
      Logs().w('DisplayPreferencesController::build', exception, stackTrace);
      return const DisplayPreferencesState();
    }
  }

  void _choose(String setting, _Value valueOf, _Change change) {
    final account = _account;
    void choose(DisplayPreferencesState current) {
      final next = change(current);
      state = AsyncData(next);
      if (valueOf(next) != valueOf(current)) {
        _track(setting, valueOf(next), account);
      }
      unawaited(_save(next));
    }

    final current = state.value;
    if (current != null) return choose(current);
    unawaited(future.then((read) => choose(state.value ?? read)));
  }

  String? get _account => ref.read(activeMatrixClientProvider)?.userID;

  /// Tracks now, or once the analytics service is ready if it is not yet;
  /// the service itself drops the event without consent. The event is of
  /// [account], who made the choice: another one never sends it.
  void _track(String setting, String value, String? account) {
    void send() {
      if (_account != account) return;
      ref.read(analyticsTrackerProvider).track('display_setting_changed', {
        'setting': setting,
        'value': value,
      });
    }

    if (ref.read(analyticsTrackerProvider) is! NoAnalyticsTracker) {
      return send();
    }
    unawaited(
      ref
          .read(analyticsServiceProvider.future)
          .then((_) => ref.mounted ? send() : null, onError: (Object _) {}),
    );
  }

  Future<void> _save(DisplayPreferencesState next) async {
    try {
      await _repository.save(next);
    } on Exception catch (exception, stackTrace) {
      // The choice holds until the next start.
      Logs().w('DisplayPreferencesController::_save', exception, stackTrace);
    }
  }

  void setDensity(ChatListDensity density) => _choose(
    'density',
    (p) => p.density.name,
    (p) => p.copyWith(density: density),
  );

  void setRoomOrder(RoomOrder order) => _choose(
    'room_order',
    (p) => p.roomOrder.name,
    (p) => p.copyWith(roomOrder: order),
  );

  void setSearchStyle(ChatListSearchStyle style) => _choose(
    'search_style',
    (p) => p.searchStyle.name,
    (p) => p.copyWith(searchStyle: style),
  );

  void setSeenStyle(SeenStyle style) => _choose(
    'seen_style',
    (p) => p.seenStyle.name,
    (p) => p.copyWith(seenStyle: style),
  );

  void setComposerStyle(ComposerStyle style) => _choose(
    'composer_style',
    (p) => p.composerStyle.name,
    (p) => p.copyWith(composerStyle: style),
  );

  void setBubbleAlign(BubbleAlign align) => _choose(
    'bubble_align',
    (p) => bubbleAlignValue(p.bubbleAlign),
    (p) => p.copyWith(bubbleAlign: align),
  );

  void setTextSize(TextSize size) => _choose(
    'text_size',
    (p) => textSizeValue(p.textSize),
    (p) => p.copyWith(textSize: size),
  );
}

/// The choices as they are now: the defaults until the storage has answered.
@Riverpod(keepAlive: true)
DisplayPreferencesState displayPreferences(Ref ref) =>
    ref.watch(displayPreferencesControllerProvider).value ??
    const DisplayPreferencesState();

/// Own messages on the right of the chat, on every screen size: the one
/// source of the bubble alignment.
@Riverpod(keepAlive: true)
bool alignOwnMessagesRight(Ref ref) =>
    ref.watch(displayPreferencesProvider).bubbleAlign == BubbleAlign.ownRight;
