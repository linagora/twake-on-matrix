import 'package:twake_chat/data/local/personalization/display_preferences_repository.dart';
import 'package:twake_chat/domain/personalization/personalize_step.dart';
import 'package:twake_chat/main.dart' as app;
import 'package:twake_chat/utils/famedlysdk_store.dart';

/// Mobile/desktop boot — the real application entry point, unchanged from
/// the pre-migration behaviour.
Future<void> initTestApp() async {
  // The personalization flow would cover the chat list after login.
  await DisplayPreferencesRepository(
    Store(),
  ).saveSeenSteps({for (final step in PersonalizeStep.values) step.id});
  app.main();
}
