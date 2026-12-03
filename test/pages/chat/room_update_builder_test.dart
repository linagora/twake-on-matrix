import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/chat/room_update_builder.dart';

import '../../fake_client.dart';

class _Builds {
  int count = 0;

  Widget call(BuildContext context) {
    count++;
    return const SizedBox();
  }
}

void main() {
  late Client client;
  late Room room;
  late _Builds builds;

  setUp(() {
    client = Client(
      'room-update-builder-test',
      httpClient: FakeMatrixApi(),
      database: MockDatabase(),
    );
    room = Room(id: '!room:example.org', client: client);
    builds = _Builds();
  });

  Future<void> pumpBuilder(
    WidgetTester tester, {
    Room? on,
    Object? Function()? select,
  }) => tester.pumpWidget(
    RoomUpdateBuilder(
      roomUpdates: (on ?? room).onUpdate.stream,
      select: select,
      builder: builds.call,
    ),
  );

  Future<void> updateRoom(WidgetTester tester, Room updated) async {
    updated.onUpdate.add(updated.id);
    await tester.pump(RoomUpdateBuilder.throttle);
  }

  testWidgets('rebuilds on each room update', (tester) async {
    await pumpBuilder(tester);

    await updateRoom(tester, room);
    await updateRoom(tester, room);

    expect(builds.count, 3);
  });

  testWidgets('a burst of room updates rebuilds at once and once after the '
      'throttle', (tester) async {
    await pumpBuilder(tester);

    for (var i = 0; i < 3; i++) {
      room.onUpdate.add(room.id);
    }
    await tester.pump(const Duration(milliseconds: 1));
    expect(builds.count, 2);

    await tester.pump(RoomUpdateBuilder.throttle);
    expect(builds.count, 3);

    await tester.pump(RoomUpdateBuilder.throttle);
  });

  testWidgets('room updates after it is removed mid-throttle build nothing', (
    tester,
  ) async {
    await pumpBuilder(tester);
    room.onUpdate.add(room.id);
    room.onUpdate.add(room.id);
    await tester.pump(const Duration(milliseconds: 1));
    expect(builds.count, 2);

    await tester.pumpWidget(const SizedBox());
    room.onUpdate.add(room.id);
    await tester.pump(RoomUpdateBuilder.throttle);
    await tester.pump(RoomUpdateBuilder.throttle);

    expect(builds.count, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with a selection, rebuilds only when the selection changes', (
    tester,
  ) async {
    await pumpBuilder(tester, select: () => room.notificationCount);

    await updateRoom(tester, room);
    expect(builds.count, 1);

    room.notificationCount = 2;
    await updateRoom(tester, room);
    expect(builds.count, 2);

    await updateRoom(tester, room);
    expect(builds.count, 2);
  });

  testWidgets('follows the room it is given', (tester) async {
    final other = Room(id: '!other:example.org', client: client);
    await pumpBuilder(tester);
    await pumpBuilder(tester, on: other);

    await updateRoom(tester, room);
    expect(builds.count, 2);

    await updateRoom(tester, other);
    expect(builds.count, 3);
  });
}
