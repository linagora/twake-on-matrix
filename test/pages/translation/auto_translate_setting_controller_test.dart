import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/translation/datasources_impl/auto_translate_setting_source.provider.dart';
import 'package:twake_chat/domain/translation/entities/auto_translate_setting.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/domain/translation/exceptions/translation_exception.dart';
import 'package:twake_chat/domain/translation/sources/auto_translate_setting_source.dart';
import 'package:twake_chat/pages/translation/auto_translate_setting_controller.dart';
import 'package:twake_chat/pages/translation/providers/auto_translate_setting_provider.dart';

class _Source implements AutoTranslateSettingSource {
  final settings = StreamController<AutoTranslateSetting>.broadcast();
  final saves = <AutoTranslateSetting>[];
  bool fails = false;
  Completer<void>? held;

  @override
  Stream<AutoTranslateSetting> watch() => settings.stream;

  @override
  Future<void> save(AutoTranslateSetting setting) async {
    await held?.future;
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

  test('holds the wanted setting while it saves', () async {
    source.held = Completer();
    container.listen(autoTranslateSettingControllerProvider, (_, _) {});

    final saving = controller().choose(TranslationLanguage.french);

    expect(container.read(autoTranslateSettingControllerProvider), (
      setting: const AutoTranslateSetting(language: TranslationLanguage.french),
      saving: true,
    ));
    source.held!.complete();
    await saving;
  });

  test('keeps the wanted setting until the account data echoes it', () async {
    container.listen(autoTranslateSettingProvider, (_, _) {});
    container.listen(autoTranslateSettingControllerProvider, (_, _) {});
    source.settings.add(const AutoTranslateSetting.off());
    await container.pump();

    await controller().choose(TranslationLanguage.french);

    expect(
      container.read(autoTranslateSettingControllerProvider)?.setting,
      const AutoTranslateSetting(language: TranslationLanguage.french),
    );

    source.settings.add(
      const AutoTranslateSetting(language: TranslationLanguage.french),
    );
    await container.pump();

    expect(container.read(autoTranslateSettingControllerProvider), isNull);
  });

  test('a failed save forgets the wanted setting', () async {
    source.fails = true;
    container.listen(autoTranslateSettingControllerProvider, (_, _) {});

    await expectLater(
      controller().turnOff(),
      throwsA(isA<AutoTranslateSaveFailed>()),
    );

    expect(container.read(autoTranslateSettingControllerProvider), isNull);
  });
}
