import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/saved_messages_room/exceptions/saved_messages_room_exception.dart';
import 'package:twake_chat/domain/saved_messages_room/repositories/saved_messages_room_repository.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/open_saved_messages_room_usecase.dart';

class _FakeRepository extends Fake implements SavedMessagesRoomRepository {
  _FakeRepository({String? stored}) : server = stored;

  String? server;
  String? synced;
  Future<void>? cleanup;
  final usableRooms = <String>{};
  final heldRooms = <String>[];
  final keptOverDuplicates = <String>[];
  final created = <String>[];
  final discarded = <String>[];
  final stored = <String>[];
  Object? createError;
  Object? saveError;

  /// Runs before each server read, to play another device.
  final beforeReads = <void Function()>[];
  int _reads = 0;

  @override
  Future<String?> fetchRoomId() async {
    if (_reads < beforeReads.length) beforeReads[_reads]();
    _reads++;
    return server;
  }

  @override
  Stream<String?> watchRoomId() => Stream.value(synced);

  @override
  Future<bool> isUsable(String roomId) async => usableRooms.contains(roomId);

  @override
  Future<String?> findOldestRoom() async => heldRooms.firstOrNull;

  @override
  Future<String> createRoom({required String name}) async {
    final error = createError;
    if (error != null) throw error;
    final roomId = '!created${created.length}:server';
    created.add(roomId);
    usableRooms.add(roomId);
    return roomId;
  }

  @override
  Future<void> saveRoomId(String roomId) async {
    final error = saveError;
    if (error != null) throw error;
    stored.add(roomId);
    server = roomId;
  }

  @override
  Future<void> discardRoom(String roomId) async => discarded.add(roomId);

  @override
  Future<void> leaveEmptyDuplicates(String keptRoomId) {
    keptOverDuplicates.add(keptRoomId);
    return cleanup ?? Future.value();
  }
}

void main() {
  const name = 'Saved messages';
  const existing = '!existing:server';
  const otherDevice = '!otherDevice:server';
  const web = '!web:server';

  test('execute_whenStoredRoomIsUsable_returnsItWithoutCreating', () async {
    // Arrange
    final repository = _FakeRepository(stored: existing)
      ..usableRooms.add(existing);

    // Act
    final roomId = await OpenSavedMessagesRoomUseCase(
      repository,
    ).execute(name: name);

    // Assert
    expect(roomId, existing);
    expect(repository.created, isEmpty);
    expect(repository.stored, isEmpty);
    expect(repository.keptOverDuplicates, [existing]);
  });

  Future<void> expectReusesTheWebRoom(_FakeRepository repository) async {
    final roomId = await OpenSavedMessagesRoomUseCase(
      repository,
    ).execute(name: name);

    expect(roomId, web);
    expect(repository.created, isEmpty);
    expect(repository.stored, [web]);
    expect(repository.keptOverDuplicates, [web]);
  }

  test('execute_whenTheWebMadeARoom_reusesAndStoresIt', () async {
    await expectReusesTheWebRoom(
      _FakeRepository()..heldRooms.addAll([web, otherDevice]),
    );
  });

  test('execute_whenStoredRoomIsNotANotesRoom_reusesTheHeldOne', () async {
    await expectReusesTheWebRoom(
      _FakeRepository(stored: existing)..heldRooms.add(web),
    );
  });

  test('execute_whenNoRoomIsStored_createsAndStoresOne', () async {
    // Arrange
    final repository = _FakeRepository();

    // Act
    final roomId = await OpenSavedMessagesRoomUseCase(
      repository,
    ).execute(name: name);

    // Assert
    expect(repository.created, [roomId]);
    expect(repository.stored, [roomId]);
    expect(repository.discarded, isEmpty);
  });

  test('execute_whenStoredRoomWasLeft_replacesIt', () async {
    // Arrange
    final repository = _FakeRepository(stored: existing);

    // Act
    final roomId = await OpenSavedMessagesRoomUseCase(
      repository,
    ).execute(name: name);

    // Assert
    expect(roomId, isNot(existing));
    expect(repository.stored, [roomId]);
  });

  test(
    'execute_whenAnotherDeviceStoredARoomBeforeTheWrite_keepsTheirs',
    () async {
      // Arrange
      final repository = _FakeRepository();
      repository.beforeReads.addAll([
        () {},
        () => repository
          ..server = otherDevice
          ..usableRooms.add(otherDevice),
      ]);

      // Act
      final roomId = await OpenSavedMessagesRoomUseCase(
        repository,
      ).execute(name: name);

      // Assert
      expect(roomId, otherDevice);
      expect(repository.stored, isEmpty);
      expect(repository.discarded, repository.created);
    },
  );

  test(
    'execute_whenAnotherDeviceStoredARoomAfterTheWrite_keepsTheirsAndOurs',
    () async {
      // Arrange
      final repository = _FakeRepository();
      repository.beforeReads.addAll([
        () {},
        () {},
        () => repository
          ..server = otherDevice
          ..usableRooms.add(otherDevice),
      ]);

      // Act
      final roomId = await OpenSavedMessagesRoomUseCase(
        repository,
      ).execute(name: name);

      // Assert
      expect(roomId, otherDevice);
      expect(repository.discarded, isEmpty);
    },
  );

  test(
    'execute_whenTheCheckAfterTheWriteFails_keepsThePublishedRoom',
    () async {
      // Arrange
      final repository = _FakeRepository();
      repository.beforeReads.addAll([
        () {},
        () {},
        () => throw SavedMessagesRoomFailedException(Exception('offline')),
      ]);

      // Act & Assert
      await expectLater(
        OpenSavedMessagesRoomUseCase(repository).execute(name: name),
        throwsA(isA<SavedMessagesRoomFailedException>()),
      );
      expect(repository.stored, repository.created);
      expect(repository.discarded, isEmpty);
    },
  );

  test(
    'execute_whenAnotherDeviceStoredARoomItLeft_keepsTheCreatedOne',
    () async {
      // Arrange
      final repository = _FakeRepository();
      repository.beforeReads.addAll([
        () {},
        () => repository.server = otherDevice,
      ]);

      // Act
      final roomId = await OpenSavedMessagesRoomUseCase(
        repository,
      ).execute(name: name);

      // Assert
      expect(roomId, repository.created.single);
      expect(repository.stored, [roomId]);
      expect(repository.discarded, isEmpty);
    },
  );

  test(
    'execute_whenTheCheckBeforeTheWriteFails_discardsTheCreatedRoom',
    () async {
      // Arrange
      final repository = _FakeRepository();
      repository.beforeReads.addAll([
        () {},
        () => throw SavedMessagesRoomFailedException(Exception('offline')),
      ]);

      // Act & Assert
      await expectLater(
        OpenSavedMessagesRoomUseCase(repository).execute(name: name),
        throwsA(isA<SavedMessagesRoomFailedException>()),
      );
      expect(repository.stored, isEmpty);
      expect(repository.discarded, repository.created);
    },
  );

  test('execute_whenSavingTheRoomFails_keepsTheCreatedRoom', () async {
    // Arrange
    final repository = _FakeRepository()
      ..saveError = SavedMessagesRoomFailedException(Exception('offline'));

    // Act & Assert
    await expectLater(
      OpenSavedMessagesRoomUseCase(repository).execute(name: name),
      throwsA(isA<SavedMessagesRoomFailedException>()),
    );
    expect(repository.discarded, isEmpty);
  });

  test('execute_whenCreationFails_throwsAndStoresNothing', () async {
    // Arrange
    final repository = _FakeRepository()
      ..createError = SavedMessagesRoomFailedException(Exception('boom'));

    // Act & Assert
    await expectLater(
      OpenSavedMessagesRoomUseCase(repository).execute(name: name),
      throwsA(isA<SavedMessagesRoomFailedException>()),
    );
    expect(repository.stored, isEmpty);
  });

  test('execute_whenTheServerCannotBeRead_reusesTheSyncedRoom', () async {
    // Arrange
    final repository = _FakeRepository()
      ..synced = existing
      ..usableRooms.add(existing);
    repository.beforeReads.add(
      () => throw SavedMessagesRoomFailedException(Exception('offline')),
    );

    // Act
    final roomId = await OpenSavedMessagesRoomUseCase(
      repository,
    ).execute(name: name);

    // Assert
    expect(roomId, existing);
    expect(repository.created, isEmpty);
    expect(repository.stored, isEmpty);
  });

  test(
    'execute_whenTheServerCannotBeReadAndNoRoomIsSynced_throwsWithoutCreating',
    () async {
      // Arrange
      final repository = _FakeRepository()..heldRooms.add(web);
      repository.beforeReads.add(
        () => throw SavedMessagesRoomFailedException(Exception('offline')),
      );

      // Act & Assert
      await expectLater(
        OpenSavedMessagesRoomUseCase(repository).execute(name: name),
        throwsA(isA<SavedMessagesRoomFailedException>()),
      );
      expect(repository.created, isEmpty);
      expect(repository.stored, isEmpty);
    },
  );

  test(
    'execute_whenAnotherDeviceStoredARoomBeforeStoringTheHeldOne_keepsTheirs',
    () async {
      // Arrange
      final repository = _FakeRepository()..heldRooms.add(web);
      repository.beforeReads.addAll([
        () {},
        () => repository
          ..server = otherDevice
          ..usableRooms.add(otherDevice),
      ]);

      // Act
      final roomId = await OpenSavedMessagesRoomUseCase(
        repository,
      ).execute(name: name);

      // Assert
      expect(roomId, otherDevice);
      expect(repository.stored, isEmpty);
    },
  );

  test('execute_returnsBeforeTheDuplicatesAreCleanedUp', () async {
    // Arrange
    final repository = _FakeRepository(stored: existing)
      ..usableRooms.add(existing)
      ..cleanup = Completer<void>().future;

    // Act
    final roomId = await OpenSavedMessagesRoomUseCase(
      repository,
    ).execute(name: name);

    // Assert
    expect(roomId, existing);
    expect(repository.keptOverDuplicates, [existing]);
  });
}
