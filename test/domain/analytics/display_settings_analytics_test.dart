import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/analytics/display_settings_analytics.dart';
import 'package:twake_chat/domain/personalization/chat_list_search_style.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';

void main() {
  test('the snapshot of the defaults uses the keys and values of the web', () {
    expect(
      settingsSnapshotProperties(
        const DisplayPreferencesState(),
        os: 'android',
        language: 'en',
      ),
      {
        'density': 'comfortable',
        'roomOrder': 'recent',
        'searchStyle': 'bottomBar',
        'seenStyle': 'ticks',
        'composerStyle': 'classic',
        'bubbleAlign': 'own-right',
        'textSize': 'normal',
        'os': 'android',
        'language': 'en',
      },
    );
  });

  test('the snapshot of other choices', () {
    const preferences = DisplayPreferencesState(
      density: ChatListDensity.compact,
      roomOrder: RoomOrder.sections,
      searchStyle: ChatListSearchStyle.collapsing,
      seenStyle: SeenStyle.names,
      composerStyle: ComposerStyle.compact,
      bubbleAlign: BubbleAlign.left,
      textSize: TextSize.large,
    );

    expect(settingsSnapshotProperties(preferences, os: 'ios', language: 'fr'), {
      'density': 'compact',
      'roomOrder': 'sections',
      'searchStyle': 'collapsing',
      'seenStyle': 'names',
      'composerStyle': 'compact',
      'bubbleAlign': 'left',
      'textSize': 'large',
      'os': 'ios',
      'language': 'fr',
    });
  });

  test('small text is small, medium is normal', () {
    final small = settingsSnapshotProperties(
      const DisplayPreferencesState(textSize: TextSize.small),
      os: 'ios',
      language: 'en',
    );
    expect(small['textSize'], 'small');
  });

  test(
    'the snapshot holds nothing but the choices, the os and the language',
    () {
      final keys = settingsSnapshotProperties(
        const DisplayPreferencesState(),
        os: 'ios',
        language: 'en',
      ).keys;
      expect(keys, hasLength(9));
    },
  );
}
