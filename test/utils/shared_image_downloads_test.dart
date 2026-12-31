import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:twake_chat/utils/shared_image_downloads.dart';

void main() {
  test('a list of images reuses its connections', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final ports = <int>{};
    server.listen((request) {
      ports.add(request.connectionInfo!.remotePort);
      request.response
        ..add([1, 2, 3])
        ..close();
    });

    final uris = [
      for (var i = 0; i < 40; i++)
        Uri.parse('http://127.0.0.1:${server.port}/$i'),
    ].iterator;
    // As many at a time as the image download queue allows.
    Future<void> worker() async {
      while (uris.moveNext()) {
        final download = SharedImageDownloads.instance.join(uris.current);
        expect((await download.response).bodyBytes, [1, 2, 3]);
        download.leave();
      }
    }

    await Future.wait([for (var i = 0; i < 4; i++) worker()]);

    expect(ports.length, lessThanOrEqualTo(8));
  });

  group('a heavy original with a thumbnail', () {
    const heavy = 2 * 1024 * 1024;
    late HttpServer server;
    late List<String> requested;
    late Uint8List original;
    late int thumbnailStatus;

    setUp(() async {
      requested = [];
      thumbnailStatus = 200;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        final path = request.uri.path;
        requested.add(path);
        final bytes = path == '/original' ? original : Uint8List(10);
        final response = request.response..contentLength = bytes.length;
        if (path == '/thumbnail') response.statusCode = thumbnailStatus;
        response.add(bytes);
        try {
          await response.close();
        } on Exception catch (_) {
          // The app dropped the original.
        }
      });
    });

    Future<int> download() async {
      final base = Uri.parse('http://127.0.0.1:${server.port}');
      final download = SharedImageDownloads.instance.join(
        base.replace(path: '/original'),
        thumbnail: base.replace(path: '/thumbnail'),
      );
      final response = await download.response;
      download.leave();
      expect(response.statusCode, 200);
      return response.bodyBytes.length;
    }

    Uint8List image(List<int> head, int length) =>
        Uint8List(length)..setAll(0, head);

    test('is dropped for the thumbnail when it is not animated', () async {
      original = image([0xFF, 0xD8], heavy);

      expect(await download(), 10);
      expect(requested, ['/original', '/thumbnail']);
    });

    test('is kept when it is animated', () async {
      original = image(ascii.encode('GIF89a'), heavy);

      expect(await download(), heavy);
      expect(requested, ['/original']);
    });

    test('is kept when it does not tell what it is early enough', () async {
      // A PNG with a long metadata chunk before its image data.
      original = image([
        0x89,
        ...ascii.encode('PNG\r\n\x1a\n'),
        ...[0, 0x10, 0, 0],
        ...ascii.encode('tEXt'),
      ], heavy)..setAll(8 + 12 + 0x100000 + 4, ascii.encode('IDAT'));
      const chunk = 16 * 1024;
      final httpClient = MockClient.streaming((request, _) async {
        requested.add(request.url.path);
        return http.StreamedResponse(
          Stream.fromIterable([
            for (var i = 0; i < heavy; i += chunk)
              Uint8List.sublistView(original, i, i + chunk),
          ]),
          200,
          contentLength: heavy,
        );
      });

      expect(await http.runWithClient(download, () => httpClient), heavy);
      expect(requested, ['/original']);
    });

    test('is kept when it is small', () async {
      original = image([0xFF, 0xD8], 50 * 1024);

      expect(await download(), 50 * 1024);
      expect(requested, ['/original']);
    });

    test('is asked again when the server has no thumbnail', () async {
      original = image([0xFF, 0xD8], heavy);
      thumbnailStatus = 404;

      expect(await download(), heavy);
      expect(requested, ['/original', '/thumbnail', '/original']);
    });

    test('is asked again when the thumbnail request fails', () async {
      original = image([0xFF, 0xD8], heavy);
      final httpClient = MockClient((request) async {
        requested.add(request.url.path);
        if (request.url.path == '/thumbnail') {
          throw http.ClientException('Connection reset', request.url);
        }
        return http.Response.bytes(original, 200);
      });

      expect(await http.runWithClient(download, () => httpClient), heavy);
      expect(requested, ['/original', '/thumbnail', '/original']);
    });

    test('is not asked again once nobody waits', () async {
      original = image([0xFF, 0xD8], heavy);
      final thumbnailAsked = Completer<void>();
      final httpClient = MockClient.streaming((request, _) {
        requested.add(request.url.path);
        if (request.url.path == '/original') {
          return Future.value(
            http.StreamedResponse(
              Stream.value(original),
              200,
              contentLength: heavy,
            ),
          );
        }
        thumbnailAsked.complete();
        return (request as http.Abortable).abortTrigger!.then(
          (_) => throw http.RequestAbortedException(request.url),
        );
      });

      await http.runWithClient(() async {
        final base = Uri.parse('http://localhost');
        final download = SharedImageDownloads.instance.join(
          base.replace(path: '/original'),
          thumbnail: base.replace(path: '/thumbnail'),
        );
        final aborted = expectLater(
          download.response,
          throwsA(isA<http.RequestAbortedException>()),
        );
        await thumbnailAsked.future;
        download.leave();
        await aborted;
      }, () => httpClient);

      expect(requested, ['/original', '/thumbnail']);
    });
  });
}
