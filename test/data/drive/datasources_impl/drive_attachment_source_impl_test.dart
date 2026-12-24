import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart'
    show
        CancelToken,
        Dio,
        DioException,
        ProgressCallback,
        RequestOptions,
        ResponseBody;
import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_attachment_source.provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_attachment_source_impl.dart';
import 'package:twake_chat/data/model/media/download_file_response.dart';
import 'package:twake_chat/data/network/dio_client.dart';
import 'package:twake_chat/data/network/media/cancel_exception.dart';
import 'package:twake_chat/data/network/media/media_api.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/di/global/network_di.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_file.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_save_exception.dart';
import 'package:twake_chat/domain/drive/services/drive_run.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/download_file_extension.dart';
import 'package:twake_drive_picker/ui.dart' show HeadlessWebViewDriveUploader;

import '../../../fake_client.dart';
import '../support/fake_http_adapter.dart';

const _roomId = '!room:example.org';
const _eventId = r'$attachment';
const _attachment = DriveAttachmentRef(roomId: _roomId, eventId: _eventId);
final _plain = utf8.encode('plain bytes');
const _softLogout = {
  'errcode': 'M_UNKNOWN_TOKEN',
  'error': 'Access token has expired',
  'soft_logout': true,
};
const _rateLimited = {
  'errcode': 'M_LIMIT_EXCEEDED',
  'error': 'Too many requests',
  'retry_after_ms': 2000,
};

class _EventStore extends MockDatabase {
  Event? event;
  Exception? error;
  var silent = false;
  var versionsSilent = false;

  @override
  Future<({Map<String, Object?> content, DateTime savedAt})?>
  getCustomCacheObject(String key) async {
    if (versionsSilent) await Completer<void>().future;
    return super.getCustomCacheObject(key);
  }

  @override
  Future<Event?> getEventById(String eventId, Room room) async {
    if (error case final error?) throw error;
    if (silent) await Completer<void>().future;
    return eventId == event?.eventId ? event : null;
  }
}

class _CancelledOnceCopied extends DriveRunCancellation {
  _CancelledOnceCopied(this.hasCopy);

  final bool Function() hasCopy;

  @override
  bool get isCancelled => super.isCancelled || hasCopy();
}

class _FakeMediaAPI extends Fake implements MediaAPI {
  List<int> served = _plain;
  Object? error;
  Completer<void>? hold;
  ProgressCallback? _onProgress;
  void Function(File file)? onServed;
  final started = Completer<void>();
  var downloads = 0;

  void receive(int bytes) => _onProgress!(bytes, -1);

  @override
  Future<DownloadFileResponse> downloadFileInfo({
    required Uri uriPath,
    required String savePath,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) async {
    if (!started.isCompleted) started.complete();
    final error = this.error;
    if (error != null) throw error;
    _onProgress = onReceiveProgress;
    downloads++;
    final file = File(savePath)..createSync(recursive: true);
    if (hold case final hold?) {
      await Future.any([hold.future, ?cancelToken?.whenCancel]);
      if (cancelToken?.isCancelled ?? false) throw CancelRequestException();
    }
    await file.writeAsBytes(served);
    onServed?.call(file);
    return DownloadFileResponse(
      statusCode: 200,
      requestOptions: RequestOptions(),
      savePath: savePath,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory temp;
  late _EventStore store;
  late _FakeMediaAPI media;
  late Client client;
  late Room room;
  late DriveRunCancellation cancellation;

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('drive_attachment_source');
    messenger.setMockMethodCallHandler(pathProvider, (_) async => temp.path);
    store = _EventStore();
    media = _FakeMediaAPI();
    getIt.registerSingleton<MediaAPI>(media);
    client = await getClient(database: store);
    room = Room(id: _roomId, client: client);
    client.rooms.add(room);
    cancellation = DriveRunCancellation();
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(pathProvider, null);
    await getIt.reset();
    temp.deleteSync(recursive: true);
  });

  Event eventOf(
    Map<String, Object?> content, {
    String? type,
    String eventId = _eventId,
  }) => Event(
    type: type ?? EventTypes.Message,
    content: content,
    eventId: eventId,
    senderId: '@bob:example.org',
    originServerTs: DateTime.utc(2026, 12, 17),
    room: room,
  );

  Map<String, Object?> plainContent({
    String msgtype = MessageTypes.File,
    String name = 'plan.pdf',
    Map<String, Object?> info = const {},
  }) => {
    'msgtype': msgtype,
    'body': name,
    'url': 'mxc://example.org/plain',
    'info': info,
  };

  Future<Map<String, Object?>> encryptedContent() async {
    final encrypted = await MatrixFile(
      bytes: _plain,
      name: 'plan.pdf',
    ).encrypt();
    media.served = encrypted.data;
    return {
      'msgtype': MessageTypes.File,
      'body': 'plan.pdf',
      'file': {
        'url': 'mxc://example.org/encrypted',
        'v': 'v2',
        'iv': encrypted.iv,
        'hashes': {'sha256': encrypted.sha256},
        'key': {
          'kty': 'oct',
          'alg': 'A256CTR',
          'ext': true,
          'key_ops': ['encrypt', 'decrypt'],
          'k': encrypted.k,
        },
      },
    };
  }

  Future<DriveAttachmentFile> fetchFrom(
    Client? client, {
    Duration idleLimit = const Duration(seconds: 60),
  }) => DriveAttachmentSourceImpl(client).fetchToLocalFile(
    _attachment,
    cancellation: cancellation,
    idleLimit: idleLimit,
  );
  Future<DriveAttachmentFile> fetch() => fetchFrom(client);

  List<String> copiesLeft() => [
    for (final entity in temp.listSync(recursive: true))
      if (entity.path.contains('/drive-')) entity.path,
  ];

  for (final (msgtype, name, mimeType) in [
    (MessageTypes.File, 'plan.pdf', 'application/pdf'),
    (MessageTypes.Image, 'photo.png', 'image/png'),
    (MessageTypes.Video, 'clip.mp4', 'video/mp4'),
    (MessageTypes.Audio, 'voice.ogg', 'audio/ogg'),
  ]) {
    test('fetches the $msgtype with its name and type', () async {
      store.event = eventOf(
        plainContent(
          msgtype: msgtype,
          name: name,
          info: {'mimetype': mimeType},
        ),
      );

      final file = await fetch();

      expect(file.name, name);
      expect(file.mimeType, mimeType);
      expect(File(file.path).readAsBytesSync(), _plain);
    });
  }

  test('reads the type from the name when the event has none', () async {
    store.event = eventOf(plainContent(name: 'photo.png'));
    expect((await fetch()).mimeType, 'image/png');
  });

  test('a file of no known type is sent as bytes', () async {
    store.event = eventOf(plainContent(name: 'notes'));
    expect((await fetch()).mimeType, 'application/octet-stream');
  });

  test('a name with folders stays in the folder of the copy', () async {
    store.event = eventOf(plainContent(name: '../../etc/plan.pdf'));

    final file = await fetch();

    expect(file.name, 'etc_plan.pdf');
    expect(file.path, startsWith('${temp.path}/decrypted/$_eventId/drive-'));
  });

  test('decrypts the file of an encrypted room', () async {
    store.event = eventOf(await encryptedContent());

    expect(File((await fetch()).path).readAsBytesSync(), _plain);
  });

  test('release deletes the copy and keeps the file the chat shows', () async {
    store.event = eventOf(plainContent());
    final source = DriveAttachmentSourceImpl(client);
    final file = await fetch();

    await source.release(file);
    await source.release(file);

    expect(copiesLeft(), isEmpty);
    expect(File('${temp.path}/$_eventId/plan.pdf').existsSync(), isTrue);
  });

  test('two fetches of one event have two copies', () async {
    store.event = eventOf(plainContent());

    final first = await fetch();
    final second = await fetch();
    await DriveAttachmentSourceImpl(client).release(first);

    expect(File(second.path).existsSync(), isTrue);
  });

  for (final (size, isRefused) in [
    (HeadlessWebViewDriveUploader.defaultMaxBytes, false),
    (HeadlessWebViewDriveUploader.defaultMaxBytes + 1, true),
  ]) {
    test(
      'a file said to be $size bytes is ${isRefused ? 'refused' : 'fetched'} '
      'against the limit of the upload',
      () async {
        store.event = eventOf(plainContent(info: {'size': size}));

        await expectLater(
          fetch(),
          isRefused ? throwsA(isA<DriveAttachmentTooLarge>()) : completes,
        );

        expect(media.started.isCompleted, !isRefused);
      },
    );
  }

  group('is unavailable, and leaves no copy,', () {
    Future<void> expectUnavailable() async {
      await expectLater(fetch(), throwsA(isA<DriveAttachmentUnavailable>()));
      expect(copiesLeft(), isEmpty);
    }

    test('when no account is active', () async {
      await expectLater(
        fetchFrom(null),
        throwsA(isA<DriveAttachmentUnavailable>()),
      );
    });

    test('when the message was deleted', () async {
      final deleted = eventOf(plainContent());
      deleted.setRedactionEvent(eventOf({}, type: EventTypes.Redaction));
      store.event = deleted;
      await expectUnavailable();
    });

    test('when the key of the message is still missing', () async {
      store.event = eventOf({
        'algorithm': AlgorithmTypes.megolmV1AesSha2,
        'url': 'mxc://example.org/forged',
      }, type: EventTypes.Encrypted);
      await expectUnavailable();
    });

    test('when the address of the file is not readable', () async {
      store.event = eventOf({...plainContent(), 'url': 'mxc://[bad'});
      await expectUnavailable();
    });

    test('when an encrypted file comes without its address', () async {
      final content = await encryptedContent();
      (content['file']! as Map).remove('url');
      store.event = eventOf(content);
      await expectUnavailable();
    });

    for (final (missing, breakFile) in <(String, void Function(Map))>[
      ('hash', (file) => file.remove('hashes')),
      ('initial vector', (file) => file['iv'] = 7),
      ('key', (file) => (file['key'] as Map).remove('k')),
      ('right to decrypt', (file) => (file['key'] as Map)['key_ops'] = []),
    ]) {
      test('when an encrypted file comes without its $missing, which is seen '
          'before the download', () async {
        final content = await encryptedContent();
        breakFile(content['file']! as Map);
        store.event = eventOf(content);
        await expectUnavailable();
        expect(media.started.isCompleted, isFalse);
      });
    }

    test(
      'when the content of an encrypted file does not match its hash',
      () async {
        store.event = eventOf(await encryptedContent());
        media.served = [...media.served.reversed];
        await expectUnavailable();
      },
    );

    test('when the session ends during the decryption', () async {
      store.event = eventOf(await encryptedContent());
      media.onServed = (_) => client.accessToken = null;
      await expectUnavailable();
    });

    test('when the server refuses the download', () async {
      store.event = eventOf(plainContent());
      media.error = Exception('404');
      await expectUnavailable();
    });

    for (final (problem, answer)
        in <(String, ResponseBody Function(RequestOptions))>[
          ('an ended session (401)', (_) => jsonResponse(_softLogout, 401)),
          ('a rate limit (429)', (_) => jsonResponse(_rateLimited, 429)),
          (
            'no network',
            (options) => throw DioException.connectionError(
              requestOptions: options,
              reason: 'offline',
            ),
          ),
        ]) {
      test('when the homeserver download fails with $problem, told like any '
          'other unavailable file', () async {
        final server = FakeHttpAdapter(answer);
        getIt
          ..unregister<MediaAPI>()
          ..registerSingleton<DioClient>(
            DioClient(Dio()..httpClientAdapter = server),
            instanceName: NetworkDI.homeDioClientName,
          )
          ..registerSingleton<MediaAPI>(MediaAPI());
        store.event = eventOf(plainContent());

        await expectUnavailable();
        expect(server.requests.single.uri.path, endsWith('/example.org/plain'));
      });
    }

    for (final (problem, failure) in <(String, Exception)>[
      ('a soft logout', MatrixException.fromJson(_softLogout)),
      ('a rate limit', MatrixException.fromJson(_rateLimited)),
      ('no network', const SocketException('offline')),
    ]) {
      test('when loading the message fails with $problem', () async {
        store
          ..event = eventOf(plainContent())
          ..error = failure;

        await expectUnavailable();
        expect(media.started.isCompleted, isFalse);
      });
    }

    test('when the downloaded file cannot be copied', () async {
      store.event = eventOf(plainContent());
      media.onServed = (file) => Process.runSync('chmod', ['000', file.path]);
      await expectUnavailable();
    });

    test('when this client has no encryption', () async {
      client = Client('plain', httpClient: FakeMatrixApi(), database: store);
      room = Room(id: _roomId, client: client);
      client.rooms.add(room);
      store.event = eventOf(await encryptedContent());
      await expectUnavailable();
    });
  });

  testWidgets('a message that does not load in 30 seconds is given up', (
    tester,
  ) async {
    store.silent = true;
    Object? error;
    unawaited(fetch().then<void>((_) {}, onError: (Object e) => error = e));

    await tester.pump(const Duration(seconds: 29));
    expect(error, isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(error, isA<DriveAttachmentUnavailable>());
  });

  group('in fake time,', () {
    const idleLimit = Duration(seconds: 60);
    late FakeAsync clock;
    DriveAttachmentFile? fetched;
    Object? error;
    var isDone = false;

    setUp(() {
      clock = FakeAsync();
      fetched = null;
      error = null;
      isDone = false;
    });

    void startFetch() {
      clock.run(
        (_) => fetchFrom(client, idleLimit: idleLimit)
            .then<void>(
              (file) => fetched = file,
              onError: (Object e) => error = e,
            )
            .whenComplete(() => isDone = true),
      );
    }

    Future<void> letFilesWork(bool Function() until, {int turns = 5000}) async {
      for (var turn = 0; turn < turns && !until(); turn++) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        clock.flushMicrotasks();
      }
    }

    for (final (name, received, stillWaiting, givenUp) in [
      (
        'a download that receives nothing for the limit is given up',
        0,
        idleLimit - const Duration(seconds: 1),
        const Duration(seconds: 1),
      ),
      (
        'a download that stops receiving after some data is given up',
        3,
        idleLimit,
        idleLimit,
      ),
    ]) {
      test(name, () async {
        store.event = eventOf(plainContent());
        media.hold = Completer<void>();
        startFetch();
        await letFilesWork(() => media.started.isCompleted);

        media.receive(received);
        clock.elapse(stillWaiting);
        await letFilesWork(() => isDone, turns: 20);
        expect(isDone, isFalse);

        clock.elapse(givenUp);
        await letFilesWork(() => isDone);
        expect(error, isA<DriveAttachmentUnavailable>());
        expect(clock.periodicTimerCount, 0);
      });
    }

    test('a slow download that still receives goes on', () async {
      store.event = eventOf(plainContent());
      media.hold = Completer<void>();
      startFetch();
      await letFilesWork(() => media.started.isCompleted);

      for (var tick = 0; tick < 5; tick++) {
        media.receive(tick + 1);
        clock.elapse(idleLimit);
      }
      media.hold!.complete();
      await letFilesWork(() => isDone);

      expect(error, isNull);
      expect(File(fetched!.path).readAsBytesSync(), _plain);
    });

    test('a file the chat already downloads is waited for while it still '
        'receives', () async {
      final event = store.event = eventOf(plainContent());
      media.hold = Completer<void>();
      clock.run((_) => unawaited(event.getFileInfo()));
      await letFilesWork(() => media.started.isCompleted);
      startFetch();
      await letFilesWork(() => clock.periodicTimerCount == 1);

      for (var tick = 0; tick < 5; tick++) {
        media.receive(tick + 1);
        clock.elapse(idleLimit);
      }
      media.hold!.complete();
      await letFilesWork(() => isDone);

      expect(error, isNull);
      expect(File(fetched!.path).readAsBytesSync(), _plain);
    });

    test('a file the chat already downloads for a forwarded copy is waited for '
        'while it still receives', () async {
      store.event = eventOf(plainContent());
      final forwarded = eventOf(plainContent(), eventId: r'$forwarded');
      media.hold = Completer<void>();
      clock.run((_) => unawaited(forwarded.getFileInfo()));
      await letFilesWork(() => media.started.isCompleted);
      startFetch();
      await letFilesWork(() => clock.periodicTimerCount == 1);

      for (var tick = 0; tick < 5; tick++) {
        media.receive(tick + 1);
        clock.elapse(idleLimit);
      }
      media.hold!.complete();
      await letFilesWork(() => isDone);

      expect(error, isNull);
      expect(File(fetched!.path).readAsBytesSync(), _plain);
    });

    test('a download that starts after a forwarded copy ended goes on, even '
        'with as many bytes as the copy had', () async {
      store.event = eventOf(plainContent());
      final forwarded = eventOf(plainContent(), eventId: r'$forwarded');
      final copy = media.hold = Completer<void>();
      clock.run((_) => unawaited(forwarded.getFileInfo()));
      await letFilesWork(() => media.started.isCompleted);
      media.receive(3);
      startFetch();
      await letFilesWork(() => clock.periodicTimerCount == 1);

      final own = media.hold = Completer<void>();
      copy.complete();
      await letFilesWork(() => media.downloads == 2);
      media.receive(3);
      clock.elapse(idleLimit);
      own.complete();
      await letFilesWork(() => isDone);

      expect(error, isNull);
      expect(File(fetched!.path).readAsBytesSync(), _plain);
    });

    test('a file of no known size is stopped once it is over the limit of '
        'Twake Drive', () async {
      store.event = eventOf(plainContent());
      media.hold = Completer<void>();
      startFetch();
      await letFilesWork(() => media.started.isCompleted);

      media.receive(HeadlessWebViewDriveUploader.defaultMaxBytes + 1);
      clock.elapse(idleLimit);
      await letFilesWork(() => isDone);

      expect(error, isA<DriveAttachmentTooLarge>());
      expect(clock.periodicTimerCount, 0);
      expect(copiesLeft(), isEmpty);
    });

    test('a file of no known size that is exactly at the limit of Twake Drive '
        'goes on', () async {
      store.event = eventOf(plainContent());
      media.hold = Completer<void>();
      startFetch();
      await letFilesWork(() => media.started.isCompleted);

      media.receive(HeadlessWebViewDriveUploader.defaultMaxBytes);
      clock.elapse(idleLimit);
      media.hold!.complete();
      await letFilesWork(() => isDone);

      expect(error, isNull);
      expect(File(fetched!.path).readAsBytesSync(), _plain);
    });

    test('a run cancelled while the address of the file is looked up stops at '
        'once', () async {
      store
        ..event = eventOf(plainContent())
        ..versionsSilent = true;
      startFetch();
      await letFilesWork(() => clock.periodicTimerCount == 1);

      clock.run((_) => cancellation.cancel());
      await letFilesWork(() => isDone, turns: 200);

      expect(error, isA<DriveRunCancelled>());
      expect(clock.periodicTimerCount, 0);
      expect(media.started.isCompleted, isFalse);
    });

    test('a download the chat started that stops receiving is given up, and '
        'the chat still gets its file', () async {
      final event = store.event = eventOf(plainContent());
      media.hold = Completer<void>();
      String? opened;
      clock.run(
        (_) => unawaited(
          event.getFileInfo().then((file) => opened = file?.filePath),
        ),
      );
      await letFilesWork(() => media.started.isCompleted);
      startFetch();
      await letFilesWork(() => clock.periodicTimerCount == 1);

      clock.elapse(idleLimit);
      await letFilesWork(() => isDone);
      expect(error, isA<DriveAttachmentUnavailable>());

      media.hold!.complete();
      await letFilesWork(() => opened != null);
      expect(File(opened!).readAsBytesSync(), _plain);
    });

    test('the idle check stops when the download ends', () async {
      store.event = eventOf(plainContent());
      startFetch();
      await letFilesWork(() => isDone);

      expect(error, isNull);
      expect(clock.periodicTimerCount, 0);
    });

    test('a download that fails stops its idle check', () async {
      store.event = eventOf(plainContent());
      media.error = const SocketException('offline');
      startFetch();
      await letFilesWork(() => isDone);

      expect(error, isA<DriveAttachmentUnavailable>());
      expect(clock.periodicTimerCount, 0);
    });

    test('a run cancelled while the file downloads stops the download and its '
        'idle check', () async {
      store.event = eventOf(plainContent());
      media.hold = Completer<void>();
      startFetch();
      await letFilesWork(() => media.started.isCompleted);
      expect(clock.periodicTimerCount, 1);

      clock.run((_) => cancellation.cancel());
      await letFilesWork(() => isDone);

      expect(error, isA<DriveRunCancelled>());
      expect(clock.periodicTimerCount, 0);
      expect(copiesLeft(), isEmpty);
    });
  });

  test('the last logout ends a download of the chat whose address is still '
      'looked up', () async {
    store.versionsSilent = true;
    var isDone = false;
    final opening = eventOf(
      plainContent(),
    ).getFileInfo().whenComplete(() => isDone = true);
    await pumpEventQueue();
    expect(isDone, isFalse);

    await DownloadFileExtension.cancelDownloadsInFlight();
    await pumpEventQueue();

    expect(isDone, isTrue);
    expect(await opening, isNull);
    expect(media.started.isCompleted, isFalse);
  });

  test('a run cancelled while the message loads stops at once', () async {
    store
      ..event = eventOf(plainContent())
      ..silent = true;
    final fetching = fetch();
    await pumpEventQueue();

    cancellation.cancel();

    await expectLater(fetching, throwsA(isA<DriveRunCancelled>()));
    expect(media.started.isCompleted, isFalse);
  });

  test('the provider follows the active account', () async {
    store.event = eventOf(plainContent());
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [activeMatrixClientProvider.overrideWithValue(client)],
    );
    Future<DriveAttachmentFile> fetchWithActive() => container
        .read(driveAttachmentSourceProvider)
        .fetchToLocalFile(
          _attachment,
          cancellation: cancellation,
          idleLimit: const Duration(seconds: 60),
        );

    expect((await fetchWithActive()).name, 'plan.pdf');
    container.updateOverrides([
      activeMatrixClientProvider.overrideWithValue(null),
    ]);
    await expectLater(
      fetchWithActive(),
      throwsA(isA<DriveAttachmentUnavailable>()),
    );
  });

  test('a cancelled run downloads nothing', () async {
    store.event = eventOf(plainContent());
    cancellation.cancel();

    await expectLater(fetch(), throwsA(isA<DriveRunCancelled>()));
    expect(media.started.isCompleted, isFalse);
  });

  test('a file of no known size that is over the limit of Twake Drive is not '
      'copied, however fast it came', () async {
    store.event = eventOf(plainContent());
    media.onServed = (file) => file.openSync(mode: FileMode.append)
      ..truncateSync(HeadlessWebViewDriveUploader.defaultMaxBytes + 1)
      ..closeSync();

    await expectLater(fetch(), throwsA(isA<DriveAttachmentTooLarge>()));
    expect(copiesLeft(), isEmpty);
  });

  test('a run cancelled while the file is copied leaves no copy', () async {
    store.event = eventOf(plainContent());
    cancellation = _CancelledOnceCopied(() => copiesLeft().isNotEmpty);

    await expectLater(fetch(), throwsA(isA<DriveRunCancelled>()));
    expect(copiesLeft(), isEmpty);
  });
}
