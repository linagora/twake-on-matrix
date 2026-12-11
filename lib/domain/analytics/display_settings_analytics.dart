import 'package:twake_chat/domain/personalization/display_preferences.dart';

/// The values of the web client: `own-right` for [BubbleAlign.ownRight],
/// `normal` for [TextSize.medium].
String bubbleAlignValue(BubbleAlign align) =>
    align == BubbleAlign.ownRight ? 'own-right' : align.name;

String textSizeValue(TextSize size) =>
    size == TextSize.medium ? 'normal' : size.name;

/// The display choices, the system and the language: nothing else.
Map<String, Object?> settingsSnapshotProperties(
  DisplayPreferencesState state, {
  required String os,
  required String language,
}) => {
  'density': state.density.name,
  'roomOrder': state.roomOrder.name,
  'searchStyle': state.searchStyle.name,
  'seenStyle': state.seenStyle.name,
  'composerStyle': state.composerStyle.name,
  'bubbleAlign': bubbleAlignValue(state.bubbleAlign),
  'textSize': textSizeValue(state.textSize),
  'os': os,
  'language': language,
};
