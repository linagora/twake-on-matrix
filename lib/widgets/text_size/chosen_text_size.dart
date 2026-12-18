import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/widgets/text_size/chosen_text_scaler.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';

class ChosenTextSize extends ConsumerWidget {
  const ChosenTextSize({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = ref.watch(
      displayPreferencesProvider.select((preferences) => preferences.textSize),
    );
    final system = MediaQuery.textScalerOf(context);
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: size == TextSize.medium
            ? system
            : ChosenTextScaler.forSize(system: system, size: size),
      ),
      child: child,
    );
  }
}
