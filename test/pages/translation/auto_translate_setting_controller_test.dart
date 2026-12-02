import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/translation/datasources_impl/auto_translate_setting_source.provider.dart';
import 'package:twake_chat/domain/translation/entities/auto_translate_setting.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/domain/translation/exceptions/translation_exception.dart';
import 'package:twake_chat/domain/translation/sources/auto_translate_setting_source.dart';
import 'package:twake_chat/pages/translation/auto_translate_setting_controller.dart';

class _Source implements AutoTranslateSettingSource {
  final settings = StreamController<AutoTranslateSetting>.broadcast();
  final saves = <AutoTranslateSetting>[];
  bool fails = false;

  @override
  Stream<AutoTranslateSetting> watch() => settings.stream;

  @override
  Future<void> save(AutoTranslateSetting setting) async {
    if (fails) throw const AutoTranslateSaveFailed();
    saves.add(setting);
  }
}

void main() {
  late _Source source;
  late ProviderContainer container;

  setUp(() {
    source = _Source();
    container = ProviderContainer.test(
      overrides: [autoTranslateSettingSourceProvider.overrideWithValue(source)],
    );
  });

  tearDown(() => source.settings.close());

  AutoTranslateSettingController controller() =>
      container.read(autoTranslateSettingControllerProvider.notifier);

  test('turnOn saves the language of the device', () async {
    await controller().turnOn(languageCode: 'ru');

    expect(source.saves, [
      const AutoTranslateSetting(language: TranslationLanguage.russian),
    ]);
  });

  test('turnOn with an unknown language saves english', () async {
    await controller().turnOn(languageCode: 'ja');

    expect(source.saves, [
      const AutoTranslateSetting(language: TranslationLanguage.english),
    ]);
  });

  test('turnOff saves off', () async {
    await controller().turnOff();

    expect(source.saves, [const AutoTranslateSetting.off()]);
  });

  test('choose saves the chosen language', () async {
    await controller().choose(TranslationLanguage.vietnamese);

    expect(source.saves, [
      const AutoTranslateSetting(language: TranslationLanguage.vietnamese),
    ]);
  });

  test('a failed save is rethrown', () async {
    source.fails = true;

    await expectLater(
      controller().turnOff(),
      throwsA(isA<AutoTranslateSaveFailed>()),
    );
  });
}
