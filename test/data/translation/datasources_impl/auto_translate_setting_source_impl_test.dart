import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/translation/datasources_impl/auto_translate_setting_source_impl.dart';
import 'package:twake_chat/data/translation/models/auto_translate_content.dart';
import 'package:twake_chat/domain/translation/entities/auto_translate_setting.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/domain/translation/exceptions/translation_exception.dart';

import 'auto_translate_setting_source_impl_test.mocks.dart';

@GenerateNiceMocks([MockSpec<Client>()])
void main() {
  late MockClient client;
  late AutoTranslateSettingSourceImpl source;

  setUp(() {
    client = MockClient();
    source = AutoTranslateSettingSourceImpl(client);
    when(client.userID).thenReturn('@me:own.org');
    when(client.prevBatch).thenReturn('s1');
    when(client.accountData).thenReturn({});
  });

  BasicEvent accountData(Map<String, Object?> content) =>
      BasicEvent(type: AutoTranslateContent.type, content: content);

  group('save', () {
    test('whenSynced_savesTheWebShape', () async {
      await source.save(
        const AutoTranslateSetting(language: TranslationLanguage.english),
      );

      verify(
        client.setAccountData('@me:own.org', AutoTranslateContent.type, {
          'enabled': true,
          'prompt': 'translate-english',
        }),
      ).called(1);
    });

    test('beforeFirstSync_refusesToSave', () async {
      when(client.prevBatch).thenReturn(null);

      await expectLater(
        source.save(const AutoTranslateSetting.off()),
        throwsA(isA<AutoTranslateSaveFailed>()),
      );
      verifyNever(client.setAccountData(any, any, any));
    });

    test('withoutClient_refusesToSave', () async {
      await expectLater(
        const AutoTranslateSettingSourceImpl(
          null,
        ).save(const AutoTranslateSetting.off()),
        throwsA(isA<AutoTranslateSaveFailed>()),
      );
    });

    test('whenServerFails_throwsTyped', () async {
      when(client.setAccountData(any, any, any)).thenThrow(Exception('down'));

      await expectLater(
        source.save(const AutoTranslateSetting.off()),
        throwsA(isA<AutoTranslateSaveFailed>()),
      );
    });
  });

  group('watch', () {
    test('withoutClient_emitsOffOnce', () async {
      expect(
        await const AutoTranslateSettingSourceImpl(null).watch().toList(),
        [const AutoTranslateSetting.off()],
      );
    });

    test('watch_followsTheSync', () async {
      final sync = CachedStreamController<SyncUpdate>();
      when(client.onSync).thenReturn(sync);
      final emitted = <AutoTranslateSetting>[];
      final subscription = source.watch().listen(emitted.add);
      addTearDown(subscription.cancel);
      await pumpEventQueue();

      final french = accountData({
        'enabled': true,
        'prompt': 'translate-french',
      });
      when(client.accountData).thenReturn({AutoTranslateContent.type: french});
      sync.add(SyncUpdate(nextBatch: 's2'));
      await pumpEventQueue();
      expect(emitted, [const AutoTranslateSetting.off()]);

      sync.add(SyncUpdate(nextBatch: 's3', accountData: [french]));
      await pumpEventQueue();

      expect(emitted, [
        const AutoTranslateSetting.off(),
        const AutoTranslateSetting(language: TranslationLanguage.french),
      ]);
    });

    test('aSyncWhileTheFirstValueIsHeld_isNotLost', () async {
      final sync = CachedStreamController<SyncUpdate>();
      when(client.onSync).thenReturn(sync);
      final emitted = <AutoTranslateSetting>[];
      late StreamSubscription<AutoTranslateSetting> subscription;
      subscription = source.watch().listen((setting) {
        emitted.add(setting);
        if (emitted.length == 1) subscription.pause();
      });
      addTearDown(subscription.cancel);
      await pumpEventQueue();

      final french = accountData({
        'enabled': true,
        'prompt': 'translate-french',
      });
      when(client.accountData).thenReturn({AutoTranslateContent.type: french});
      sync.add(SyncUpdate(nextBatch: 's2', accountData: [french]));
      await pumpEventQueue();
      subscription.resume();
      await pumpEventQueue();

      expect(emitted, [
        const AutoTranslateSetting.off(),
        const AutoTranslateSetting(language: TranslationLanguage.french),
      ]);
    });

    test('anUnchangedValue_isNotEmittedAgain', () async {
      final sync = CachedStreamController<SyncUpdate>();
      when(client.onSync).thenReturn(sync);
      final emitted = <AutoTranslateSetting>[];
      final subscription = source.watch().listen(emitted.add);
      addTearDown(subscription.cancel);
      await pumpEventQueue();

      sync.add(
        SyncUpdate(nextBatch: 's2', accountData: [accountData(const {})]),
      );
      await pumpEventQueue();

      expect(emitted, [const AutoTranslateSetting.off()]);
    });

    test('aWebOnlyLanguage_isNeverOverwrittenByReading', () async {
      when(client.onSync).thenReturn(CachedStreamController<SyncUpdate>());
      when(client.accountData).thenReturn({
        AutoTranslateContent.type: accountData({
          'enabled': true,
          'prompt': 'translate-german',
        }),
      });

      expect(await source.watch().first, const AutoTranslateSetting.off());
      await pumpEventQueue();

      verifyNever(client.setAccountData(any, any, any));
    });
  });
}
