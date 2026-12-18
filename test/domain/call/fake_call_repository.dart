import 'dart:async';

import 'package:twake_chat/domain/exception/call/call_exception.dart';
import 'package:twake_chat/domain/model/call/call_models.dart';
import 'package:twake_chat/domain/model/call/call_participant.dart';
import 'package:twake_chat/domain/model/call/call_person.dart';
import 'package:twake_chat/domain/model/call/call_ring.dart';
import 'package:twake_chat/domain/repository/call/call_repository.dart';

const testMembershipEventId = r'$membership';

const testServer = CallServer(url: 'wss://lk.test', token: 'jwt');

CallParticipant participant(String id, {bool isLocal = false}) =>
    CallParticipant(
      id: id,
      userId: id.substring(0, id.lastIndexOf(':')),
      isLocal: isLocal,
      isMicrophoneOn: true,
      isCameraOn: false,
      isSpeaking: false,
    );

class FakeCallRepository implements CallRepository {
  FakeCallRepository({
    this.roomInfo = const CallRoomInfo(
      isEncrypted: false,
      isDirect: false,
      canJoin: true,
      isVoiceRoom: false,
    ),
    this.fetchError,
    this.connectError,
    this.joinError,
    this.leaveError,
    this.mediaError,
  });

  CallRoomInfo roomInfo;
  CallException? fetchError;
  CallException? connectError;
  CallException? joinError;
  CallException? leaveError;
  CallException? mediaError;
  CallException? declineError;
  CallException? lineError;
  DateTime? closedAt;
  Object? staleError;
  Object? ringError;
  Object? pushRulesError;

  /// What `hasOtherMembers` answers.
  bool othersInCall = false;

  /// What `hasOtherMembers` throws instead, when set.
  Object? othersError;
  CallException? disconnectError;
  Completer<void>? connectGate;
  Completer<void>? leaveGate;
  Completer<void>? joinGate;

  /// The camera changes only once this completes.
  Completer<void>? cameraGate;

  /// The speaker changes only once this completes.
  Completer<void>? speakerGate;

  /// The gates the speaker changes waited on, in order.
  final speakerGateOf = <Completer<void>>[];

  /// The ring is sent only once this completes.
  Completer<void>? ringGate;

  CallMediaState? connectedMedia;
  final calls = <String>[];
  final participants = StreamController<List<CallParticipant>>.broadcast();
  final encryptions = StreamController<void>.broadcast();
  final rings = StreamController<List<CallRing>>.broadcast();
  final missedCalls = StreamController<MissedCall>.broadcast();
  final declines = StreamController<void>.broadcast();

  @override
  Stream<void> watchRoomEncrypted(CallRoom room) => encryptions.stream;

  Completer<void>? roomsGate;

  @override
  Future<void> waitForRooms() async => await roomsGate?.future;

  @override
  CallRoomInfo getRoomInfo(CallRoom room) => roomInfo;

  @override
  Future<CallServer> fetchServer(CallJoin join) async {
    calls.add('fetchServer ${join.room.id} ${join.serviceUrl}');
    if (fetchError case final error?) throw error;
    return testServer;
  }

  @override
  Future<void> endStaleOwnMembership(CallRoom room) async {
    calls.add('endStale ${room.id}');
    if (staleError case final error?) throw error;
  }

  @override
  Future<String> joinMembership(CallJoin join) async {
    calls.add('join ${join.room.id} video=${join.isVideo}');
    await joinGate?.future;
    if (joinError case final error?) throw error;
    return testMembershipEventId;
  }

  @override
  bool hasOtherMembers(CallRoom room) {
    if (othersError case final error?) throw error;
    return othersInCall;
  }

  /// What `watchPeople` emits.
  final people = StreamController<List<CallPerson>>.broadcast();

  @override
  Stream<List<CallPerson>> watchPeople(CallRoom room) => people.stream;

  @override
  Future<void> sendRing(
    CallJoin join, {
    required String membershipEventId,
  }) async {
    calls.add(
      'ring ${join.room.id} video=${join.isVideo} '
      'membership=$membershipEventId',
    );
    await ringGate?.future;
    if (ringError case final error?) throw error;
  }

  @override
  Future<void> sendCallStarted(
    CallJoin join, {
    required String membershipEventId,
  }) async {
    calls.add(
      'started ${join.room.id} video=${join.isVideo} '
      'membership=$membershipEventId',
    );
    await ringGate?.future;
    if (ringError case final error?) throw error;
  }

  @override
  Stream<void> watchRingDeclined(CallRoom room) => declines.stream;

  @override
  Future<void> declineRing(CallRing ring) async {
    calls.add('decline ${ring.eventId}');
    if (declineError case final error?) throw error;
  }

  @override
  Stream<List<CallRing>> watchRings() => rings.stream;

  @override
  Stream<MissedCall> watchMissedCalls() => missedCalls.stream;

  @override
  Future<void> ensureCallRingPushRules() async {
    calls.add('ensureCallRingPushRules');
    if (pushRulesError case final error?) throw error;
  }

  @override
  void closeCall(CallRoom room, {required DateTime endedAt}) =>
      closedAt = endedAt;

  @override
  Future<void> sendCallLine(CallRoom room) async {
    calls.add('line ${room.id}');
    if (lineError case final error?) throw error;
  }

  @override
  Future<void> leaveMembership(CallRoom room) async {
    calls.add('leave ${room.id}');
    await leaveGate?.future;
    if (leaveError case final error?) throw error;
  }

  @override
  Future<void> connectMedia(CallServer server, CallMediaState media) async {
    connectedMedia = media;
    calls.add(
      'connect mic=${media.isMicrophoneOn} camera=${media.isCameraOn} '
      'encrypted=${media.isEncrypted}',
    );
    await connectGate?.future;
    if (connectError case final error?) throw error;
  }

  @override
  void startMediaKeys(CallRoom room) => calls.add('startKeys ${room.id}');

  @override
  Future<void> stopMediaKeys() async => calls.add('stopKeys');

  /// The media disconnects only once this completes.
  Completer<void>? disconnectGate;

  @override
  Future<void> disconnectMedia() async {
    calls.add('disconnect');
    await disconnectGate?.future;
    if (disconnectError case final error?) throw error;
  }

  @override
  Future<void> setMicrophone({required bool isOn}) async {
    calls.add('microphone $isOn');
    if (mediaError case final error?) throw error;
  }

  @override
  Future<void> setCamera({required bool isOn}) async {
    calls.add('camera $isOn');
    await cameraGate?.future;
    if (mediaError case final error?) throw error;
  }

  @override
  Future<void> setSpeaker({required bool isOn, required bool isForced}) async {
    calls.add('speaker $isOn forced=$isForced');
    if (speakerGate case final gate?) {
      speakerGateOf.add(gate);
      await gate.future;
    }
  }

  @override
  Stream<List<CallParticipant>> watchParticipants(CallRoom room) =>
      participants.stream;
}
