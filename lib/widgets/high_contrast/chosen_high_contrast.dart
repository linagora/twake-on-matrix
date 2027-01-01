import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';

/// Sets [MediaQueryData.highContrast] to what the app shows below it: the
/// choice made in the app, or what the system asks until one is made.
///
/// The system asks for it with « Increase Contrast » on iOS and with a
/// contrast above the standard one on Android 14 and later; an older Android
/// never does.
class ChosenHighContrast extends ConsumerWidget {
  const ChosenHighContrast({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chosen = ref.watch(
      displayPreferencesProvider.select(
        (preferences) => preferences.highContrast,
      ),
    );
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(highContrast: chosen),
      child: child,
    );
  }
}
