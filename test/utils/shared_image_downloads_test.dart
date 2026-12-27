import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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
}
