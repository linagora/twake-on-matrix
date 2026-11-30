import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/thread/sources/thread_room_source.dart';

import '../../../domain/model/room/room_extension_test.mocks.dart';

void main() {
  test('gives up on a thread root that does not arrive within 10 seconds', () {
    fakeAsync((async) {
      final room = MockRoom();
      when(
        room.getEventById(r'$root'),
      ).thenAnswer((_) => Completer<Event?>().future);
      var done = false;
      Event? root;
      ThreadRoomSource(room, r'$root').loadRoot().then((event) {
        done = true;
        root = event;
      });

      async.elapse(const Duration(seconds: 9));
      expect(done, isFalse);

      async.elapse(const Duration(seconds: 1));
      expect(done, isTrue);
      expect(root, isNull);
    });
  });
}
