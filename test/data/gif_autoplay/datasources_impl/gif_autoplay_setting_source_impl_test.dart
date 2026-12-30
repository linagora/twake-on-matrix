import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/gif_autoplay/datasources_impl/gif_autoplay_setting_source_impl.dart';
import 'package:twake_chat/data/gif_autoplay/models/gif_autoplay_content.dart';
import 'package:twake_chat/domain/gif_autoplay/exceptions/gif_autoplay_exception.dart';

import 'gif_autoplay_setting_source_impl_test.mocks.dart';

@GenerateNiceMocks([MockSpec<Client>()])
void main() {
  late MockClient client;
  late CachedStreamController<SyncUpdate> sync;
  late GifAutoplaySettingSourceImpl source;

  setUp(() {
    client = MockClient();
    sync = CachedStreamController<SyncUpdate>();
    source = GifAutoplaySettingSourceImpl(client);
    when(client.userID).thenReturn('@me:own.org');
    when(client.prevBatch).thenReturn('s1');
    when(client.accountData).thenReturn({});
    when(client.onSync).thenReturn(sync);
  });

  BasicEvent store(Map<String, Object?> content) {
    final event = BasicEvent(type: GifAutoplayContent.type, content: content);
    when(client.accountData).thenReturn({GifAutoplayContent.type: event});
    return event;
  }

  Future<void> syncWith(List<BasicEvent>? accountData) async {
    sync.add(SyncUpdate(nextBatch: 's2', accountData: accountData));
    await pumpEventQueue();
  }

  Future<List<bool?>> watched() async {
    final emitted = <bool?>[];
    final subscription = source.watch().listen(emitted.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    return emitted;
  }

  group('save', () {
    Matcher failsTyped() => throwsA(isA<GifAutoplaySaveFailed>());

    test('whenSynced_savesTheWebShape', () async {
      await source.save(enabled: false);

      verify(
        client.setAccountData('@me:own.org', GifAutoplayContent.type, {
          'enabled': false,
        }),
      ).called(1);
    });

    test('beforeFirstSync_refusesToSave', () async {
      when(client.prevBatch).thenReturn(null);

      await expectLater(source.save(enabled: true), failsTyped());
      verifyNever(client.setAccountData(any, any, any));
    });

    test('withoutClient_refusesToSave', () async {
      const signedOut = GifAutoplaySettingSourceImpl(null);

      await expectLater(signedOut.save(enabled: true), failsTyped());
    });

    test('whenServerFails_throwsTyped', () async {
      when(client.setAccountData(any, any, any)).thenThrow(Exception('down'));

      await expectLater(source.save(enabled: true), failsTyped());
    });
  });

  group('watch', () {
    test('withoutClient_emitsNoChoiceOnce', () async {
      const signedOut = GifAutoplaySettingSourceImpl(null);

      expect(await signedOut.watch().toList(), [null]);
    });

    test('withASavedChoice_emitsItFirst', () async {
      store({'enabled': false});

      expect(await watched(), [false]);
    });

    test('whenAccountDataCannotBeLoaded_stillFollowsTheSync', () async {
      when(
        client.accountDataLoading,
      ).thenAnswer((_) => Future<void>.error(Exception('unreadable')));
      final emitted = await watched();

      await syncWith([
        store({'enabled': false}),
      ]);

      expect(emitted, [null, false]);
    });

    test('followsOnlyASyncOfThisType', () async {
      final emitted = await watched();

      final saved = store({'enabled': false});
      await syncWith(null);
      expect(emitted, [null]);

      await syncWith([saved]);
      expect(emitted, [null, false]);
    });

    test('anUnchangedValue_isNotEmittedAgain', () async {
      final saved = store({'enabled': true});
      final emitted = await watched();

      await syncWith([saved]);

      expect(emitted, [true]);
    });

    test('withNoChoice_neverUploadsOne', () async {
      await watched();

      verifyNever(client.setAccountData(any, any, any));
    });
  });
}
