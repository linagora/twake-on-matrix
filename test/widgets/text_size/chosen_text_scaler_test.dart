import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/widgets/text_size/chosen_text_scaler.dart';

void main() {
  test('large is 1.15 times the system size', () {
    const scaler = ChosenTextScaler(system: TextScaler.noScaling, factor: 1.15);

    expect(scaler.scale(17), closeTo(19.55, 1e-9));
  });

  test('the sizes are 0.9, 1 and 1.15', () {
    expect(
      TextSize.values
          .map(
            (size) => ChosenTextScaler.forSize(
              system: TextScaler.noScaling,
              size: size,
            ).factor,
          )
          .toList(),
      [0.9, 1.0, 1.15],
    );
  });

  test('the choice multiplies the system size', () {
    final scaler = ChosenTextScaler.forSize(
      system: const TextScaler.linear(2),
      size: TextSize.large,
    );

    expect(scaler.scale(17), closeTo(17 * 2.3, 1e-9));
  });

  test('a clamp still caps the chosen size', () {
    final scaler = ChosenTextScaler.forSize(
      system: const TextScaler.linear(1.3),
      size: TextSize.large,
    ).clamp(maxScaleFactor: 1.3);

    expect(scaler.scale(17), closeTo(17 * 1.3, 1e-9));
  });

  test('two scalers of the same system and size are equal', () {
    expect(
      ChosenTextScaler.forSize(
        system: TextScaler.noScaling,
        size: TextSize.small,
      ),
      ChosenTextScaler.forSize(
        system: TextScaler.noScaling,
        size: TextSize.small,
      ),
    );
  });
}
