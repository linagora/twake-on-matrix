import 'package:twake_chat/domain/personalization/display_preferences.dart';

String bubbleAlignValue(BubbleAlign align) =>
    align == BubbleAlign.ownRight ? 'own-right' : align.name;

String textSizeValue(TextSize size) =>
    size == TextSize.medium ? 'normal' : size.name;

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
