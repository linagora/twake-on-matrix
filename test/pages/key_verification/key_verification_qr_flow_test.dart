import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:twake_chat/domain/app_state/recovery/self_verification_state.dart';
import 'package:twake_chat/domain/usecase/recovery/start_self_verification_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/bootstrap/bootstrap_providers.dart';
import 'package:twake_chat/pages/bootstrap/bootstrap_state.dart';
import 'package:twake_chat/pages/bootstrap/bootstrap_view_model.dart';
import 'package:twake_chat/pages/bootstrap/verify_device_option.dart';
import 'package:twake_chat/pages/bootstrap/verify_device_screen.dart';
import 'package:twake_chat/pages/key_verification/key_verification_dialog.dart';
import 'package:twake_chat/pages/key_verification/key_verification_qr_view.dart';
import 'package:twake_chat/presentation/enum/key_verification/key_verification_code_enum.dart';
import 'package:twake_chat/utils/client_manager.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/key_verification_extension.dart';
import 'package:twake_chat/widgets/twake_components/twake_qr_code_view.dart';

import '../../fake_client.dart';

const _userWithCrossSigningKeys = '@test:fakeServer.notExisting';
const _otherPerson = '@othertest:fakeServer.notExisting';
const _otherPersonDevice = 'FOXDEVICE';
const _firstSecretRetry = Duration(seconds: 10);
const _secondSecretRetry = Duration(seconds: 60);
const _peerDevice = 'OTHERDEVICE';
const _transactionId = 'qr-transaction';
const _waiting = 'Check your other device';
const _confirmTitle = 'Does your other device show a green check?';

const _allMethods = {
  KeyVerificationMethod.numbers,
  KeyVerificationMethod.emoji,
  KeyVerificationMethod.qrShow,
};

const _scannerMethods = [
  EventTypes.Sas,
  EventTypes.QRScan,
  EventTypes.Reciprocate,
];

class _FakeInteractor implements StartSelfVerificationInteractor {
  final KeyVerification request;

  _FakeInteractor(this.request);

  @override
  Future<SelfVerificationState> execute({required Client client}) async =>
      SelfVerificationState.started(request: request);
}

class _RecordingRequest extends KeyVerification {
  final sentTypes = <String>[];
  bool isOffline = false;
  bool failsAfterSending = false;
  Completer<void>? sending;
  Future<void> Function()? afterSending;

  _RecordingRequest({
    required super.encryption,
    required super.userId,
    super.deviceId,
  });

  @override
  Future<void> send(String type, Map<String, dynamic> payload) async {
    makePayload(payload);
    if (isOffline) throw Exception('offline');
    sentTypes.add(type);
    await sending?.future;
    await afterSending?.call();
    if (failsAfterSending) throw Exception('signature not uploaded');
  }
}

class _NumbersRequest extends _RecordingRequest {
  bool? answer;

  _NumbersRequest({required super.encryption, required super.userId});

  @override
  KeyVerificationState get state => KeyVerificationState.askSas;

  @override
  List<String> get sasTypes => ['decimal'];

  @override
  List<int> get sasNumbers => [1234, 5678, 9012];

  @override
  Future<void> acceptSas() async => answer = true;

  @override
  Future<void> rejectSas() async => answer = false;
}

class _SwitchableNetwork extends http.BaseClient {
  final _server = FakeMatrixApi();
  final sentRoomEvents = <String>[];
  bool isOffline = false;
  Completer<void>? answering;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (isOffline) throw http.ClientException('offline', request.url);
    await answering?.future;
    if (path.contains('/send/')) {
      sentRoomEvents.add(request.url.pathSegments.reversed.elementAt(1));
      return http.StreamedResponse(
        Stream.value(utf8.encode('{"event_id": "\$sent"}')),
        200,
      );
    }
    return _server.send(request);
  }
}

class _UnstorableKey extends CrossSigningKey {
  _UnstorableKey(CrossSigningKey key)
    : super.fromJson(key.toJson(), key.client);

  @override
  Future<void> setVerified(bool newVerified, [bool sign = true]) async {
    setDirectVerified(newVerified);
    throw Exception('database closed');
  }
}

enum _EntryPoint { deviceList, recovery }

void main() {
  late Client client;
  final network = _SwitchableNetwork();

  void makeSessionUnverified() {
    final session =
        client.userDeviceKeys[client.userID]!.deviceKeys[client.deviceID]!;
    session.signatures = {};
  }

  setUpAll(() async {
    await getClient();
    client = Client(
      'qr-verification-test',
      httpClient: network,
      sendTimelineEventTimeout: ClientManager.pendingSendTimeout,
      database: await MatrixSdkDatabase.init(
        'qr-verification-test',
        database: await databaseFactoryFfiNoIsolate.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(singleInstance: false),
        ),
      ),
    );
    FakeMatrixApi.client = client;
    await client.checkHomeserver(
      Uri.parse('https://fakeServer.notExisting'),
      checkWellKnown: false,
    );
    await client.init(
      newToken: 'abcd',
      newUserID: _userWithCrossSigningKeys,
      newHomeserver: client.homeserver,
      newDeviceName: 'Text Matrix Client',
      newDeviceID: 'GHTYAJCE',
    );
    await client.updateUserDeviceKeys(additionalUsers: {_otherPerson});
    makeSessionUnverified();
  });

  setUp(() {
    client.verificationMethods = _allMethods;
    network
      ..isOffline = false
      ..answering = null
      ..sentRoomEvents.clear();
  });

  _RecordingRequest newRequest({
    String? userId,
    String deviceId = _peerDevice,
  }) => _RecordingRequest(
    encryption: client.encryption!,
    userId: userId ?? client.userID!,
    deviceId: deviceId,
  )..transactionId = _transactionId;

  Future<void> receive(
    WidgetTester tester,
    KeyVerification request,
    String type,
    Map<String, dynamic> content,
  ) async {
    await tester.runAsync(
      () => request.handlePayload(type, {
        'from_device': _peerDevice,
        'transaction_id': _transactionId,
        ...content,
      }),
    );
    await tester.pump();
  }

  Future<void> receiveReady(
    WidgetTester tester,
    KeyVerification request, [
    List<String> methods = _scannerMethods,
  ]) => receive(tester, request, EventTypes.KeyVerificationReady, {
    'methods': methods,
  });

  Future<void> receiveRequest(WidgetTester tester, KeyVerification request) =>
      receive(tester, request, EventTypes.KeyVerificationRequest, {
        'methods': _scannerMethods,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });

  Future<void> receiveScanWithoutSecret(
    WidgetTester tester,
    KeyVerification request,
  ) => receive(tester, request, EventTypes.KeyVerificationStart, {
    'method': EventTypes.Reciprocate,
  });

  Future<void> receiveScan(WidgetTester tester, KeyVerification request) =>
      receive(tester, request, EventTypes.KeyVerificationStart, {
        'method': EventTypes.Reciprocate,
        'secret': request.qrCode!.randomSharedSecret,
      });

  Future<void> pumpEntryPoint(
    WidgetTester tester,
    _EntryPoint entryPoint,
    KeyVerification request,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: ProviderContainer.test(
          retry: (_, _) => null,
          overrides: [
            bootstrapViewModelProvider(
              client,
              wipe: false,
            ).overrideWithValue(const BootstrapVerifyDeviceState()),
            startSelfVerificationInteractorProvider.overrideWithValue(
              _FakeInteractor(request),
            ),
          ],
        ),
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          locale: const Locale('en'),
          localizationsDelegates: const [
            L10n.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: L10n.supportedLocales,
          home: const SizedBox.shrink(),
        ),
      ),
    );
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            MaterialPageRoute<void>(
              builder: (_) => switch (entryPoint) {
                _EntryPoint.deviceList => KeyVerificationDialog(
                  request: request,
                ),
                _EntryPoint.recovery => VerifyDeviceScreen(
                  client: client,
                  wipe: false,
                  onResetEncryption: () async => false,
                  options: const [
                    VerifyDeviceOption(
                      icon: Icons.smartphone_outlined,
                      title: 'Use another device',
                      subtitle: '',
                      isUseAnotherDevice: true,
                    ),
                  ],
                ),
              },
            ),
          ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    if (entryPoint == _EntryPoint.recovery) {
      await tester.tap(find.text('Use another device'));
      await tester.pump();
      await tester.pump();
    }
  }

  Future<void> settleRealIo(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> tapAndSettle(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await settleRealIo(tester);
  }

  Future<void> closeFlowAndStopTimeout(WidgetTester tester) async {
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await settleRealIo(tester);
  }

  void flowTest(String description, WidgetTesterCallback body) =>
      testWidgets(description, (tester) async {
        await body(tester);
        await closeFlowAndStopTimeout(tester);
      });

  for (final entryPoint in _EntryPoint.values) {
    group('From the ${entryPoint.name} entry point', () {
      flowTest('shows the exact code bytes once a scanner accepted', (
        tester,
      ) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);
        expect(find.text(_waiting), findsOneWidget);

        await receiveReady(tester, request);

        final code = tester.widget<TwakeQrCodeView>(
          find.byType(TwakeQrCodeView),
        );
        expect(code.bytes, request.qrCode!.qrDataRawBytes);
        expect(
          find.text('Use your other device to scan this code.'),
          findsOneWidget,
        );
        expect(find.text('Compare emojis instead'), findsOneWidget);
        expect(find.text(_waiting), findsNothing);
      });

      flowTest('starts the emoji comparison instead of the code', (
        tester,
      ) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);
        await receiveReady(tester, request);

        await tapAndSettle(tester, 'Compare emojis instead');

        expect(request.sentTypes, [EventTypes.KeyVerificationStart]);
        expect(request.state, KeyVerificationState.waitingAccept);
        expect(find.byType(TwakeQrCodeView), findsNothing);
      });

      flowTest('offers the numbers when the app has no emojis', (tester) async {
        client.verificationMethods = {
          KeyVerificationMethod.numbers,
          KeyVerificationMethod.qrShow,
        };
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);
        await receiveReady(tester, request);

        await tapAndSettle(tester, 'Compare numbers instead');

        expect(request.state, KeyVerificationState.waitingAccept);
      });

      flowTest('shows no code to a peer without a scanner', (tester) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);

        await receiveReady(tester, request, [EventTypes.Sas]);

        expect(find.byType(KeyVerificationQrView), findsNothing);
        expect(request.state, KeyVerificationState.waitingAccept);
      });

      flowTest('compares the numbers with a numbers-only peer', (tester) async {
        final request = _NumbersRequest(
          encryption: client.encryption!,
          userId: client.userID!,
        );
        await pumpEntryPoint(tester, entryPoint, request);

        expect(find.text('1234-5678-9012'), findsOneWidget);
        await tester.tap(find.text('They match'));
        expect(request.answer, isTrue);
      });

      flowTest('Yes completes the verification', (tester) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);
        await receiveReady(tester, request);
        await receiveScan(tester, request);

        expect(find.text(_confirmTitle), findsOneWidget);
        expect(find.byType(TwakeQrCodeView), findsNothing);
        expect(find.text('Device verified'), findsNothing);

        await tapAndSettle(tester, 'Yes');

        expect(request.sentTypes, [EventTypes.KeyVerificationDone]);
        expect(request.state, KeyVerificationState.done);
        expect(find.text('Device verified'), findsOneWidget);

        await tester.pump(_firstSecretRetry);
        await settleRealIo(tester);
        await tester.pump(_secondSecretRetry);
      });

      flowTest('No cancels the request', (tester) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);
        await receiveReady(tester, request);
        await receiveScan(tester, request);

        await tapAndSettle(tester, 'No');

        expect(request.sentTypes, [EventTypes.KeyVerificationCancel]);
        expect(request.canceledCode, 'm.user');
        expect(find.text('Verification failed'), findsOneWidget);
        expect(find.text('Device verified'), findsNothing);
      });

      flowTest('a remote cancel ends the flow', (tester) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);
        await receiveReady(tester, request);

        await receive(tester, request, EventTypes.KeyVerificationCancel, {
          'code': 'm.user',
          'reason': 'closed',
        });

        expect(find.text('Verification failed'), findsOneWidget);
        expect(find.byType(TwakeQrCodeView), findsNothing);
      });

      flowTest('an unanswered code times out', (tester) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);
        await receiveReady(tester, request);

        await tester.pump(KeyVerificationExtension.requestLifetime);
        await settleRealIo(tester);

        expect(request.canceledCode, 'm.timeout');
        expect(find.text('Verification failed'), findsOneWidget);
      });

      flowTest('an unanswered code times out offline', (tester) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);
        await receiveReady(tester, request);
        request.isOffline = true;

        await tester.pump(KeyVerificationExtension.requestLifetime);
        await settleRealIo(tester);

        expect(request.sentTypes, isEmpty);
        expect(request.canceledCode, 'm.timeout');
        expect(find.text('Verification failed'), findsOneWidget);
      });

      flowTest('No ends the flow offline', (tester) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);
        await receiveReady(tester, request);
        await receiveScan(tester, request);
        request.isOffline = true;

        await tapAndSettle(tester, 'No');

        expect(request.sentTypes, isEmpty);
        expect(request.canceledCode, 'm.user');
        expect(find.text('Verification failed'), findsOneWidget);
      });

      flowTest('No ends the flow when the cancel never gets through', (
        tester,
      ) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);
        await receiveReady(tester, request);
        await receiveScan(tester, request);
        final sending = request.sending = Completer();

        await tapAndSettle(tester, 'No');
        await tester.pump(KeyVerificationExtension.serverAnswerLimit);
        await settleRealIo(tester);

        expect(request.canceledCode, 'm.user');
        expect(find.text('Verification failed'), findsOneWidget);

        sending.complete();
        await settleRealIo(tester);

        expect(request.canceledCode, 'm.user');
        expect(find.text('Verification failed'), findsOneWidget);
      });

      flowTest('a comparison that cannot start says so and can be retried', (
        tester,
      ) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);
        await receiveReady(tester, request);
        request.isOffline = true;

        await tapAndSettle(tester, 'Compare emojis instead');

        expect(find.textContaining('Check your connection'), findsOneWidget);

        request.isOffline = false;
        await tapAndSettle(tester, 'Compare emojis instead');

        expect(request.sentTypes, [EventTypes.KeyVerificationStart]);
        expect(request.state, KeyVerificationState.waitingAccept);
      });

      flowTest('offline, the comparison and Yes leave nothing to send later', (
        tester,
      ) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);
        await receiveReady(tester, request);
        network.isOffline = true;

        await tapAndSettle(tester, 'Compare emojis instead');
        await receiveScan(tester, request);
        await tapAndSettle(tester, 'Yes');

        expect(request.sentTypes, isEmpty);
        expect(request.state, KeyVerificationState.confirmQRScan);
        expect(find.textContaining('Check your connection'), findsOneWidget);
      });

      for (final arrivesBeforeOpening in [true, false]) {
        flowTest('refuses a scan of a code never made, received '
            '${arrivesBeforeOpening ? 'before' : 'after'} opening', (
          tester,
        ) async {
          final request = newRequest();
          await receiveRequest(tester, request);
          if (arrivesBeforeOpening) {
            await receiveScanWithoutSecret(tester, request);
            expect(request.state, KeyVerificationState.confirmQRScan);
            await pumpEntryPoint(tester, entryPoint, request);
          } else {
            await pumpEntryPoint(tester, entryPoint, request);
            await receiveScanWithoutSecret(tester, request);
          }

          expect(find.text(_confirmTitle), findsNothing);
          expect(find.text('Yes'), findsNothing);

          await settleRealIo(tester);

          expect(request.canceledCode, 'm.unexpected_message');
          expect(request.sentTypes, [EventTypes.KeyVerificationCancel]);
          expect(find.text('Verification failed'), findsOneWidget);
        });
      }

      flowTest('Yes offline says so and can be tried again', (tester) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);
        await receiveReady(tester, request);
        await receiveScan(tester, request);
        request.isOffline = true;

        final ownKeys = client.userDeviceKeys[client.userID]!;
        final comparedKeys = [
          ownKeys.masterKey!,
          ownKeys.deviceKeys[request.deviceId]!,
        ];
        final verifiedBefore = [
          for (final key in comparedKeys) key.directVerified,
        ];

        await tapAndSettle(tester, 'Yes');

        expect([
          for (final key in comparedKeys) key.directVerified,
        ], verifiedBefore);
        expect(find.textContaining('Check your connection'), findsOneWidget);
        expect(find.text('Device verified'), findsNothing);

        request.isOffline = false;
        await tapAndSettle(tester, 'Yes');

        expect(request.sentTypes, [EventTypes.KeyVerificationDone]);
        expect(find.text('Device verified'), findsOneWidget);

        await tester.pump(_firstSecretRetry);
        await settleRealIo(tester);
        await tester.pump(_secondSecretRetry);
      });

      flowTest('a failure after the confirmation left does not deny it', (
        tester,
      ) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);
        await receiveReady(tester, request);
        await receiveScan(tester, request);
        request.failsAfterSending = true;

        await tapAndSettle(tester, 'Yes');

        expect(request.sentTypes, [EventTypes.KeyVerificationDone]);
        expect(find.textContaining("wasn't sent"), findsNothing);
        expect(
          find.text(
            "The verification isn't complete. "
            'Check your connection and try again.',
          ),
          findsOneWidget,
        );
        request.failsAfterSending = false;
      });

      testWidgets('closing the flow offline cancels the request', (
        tester,
      ) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);
        await receiveReady(tester, request);
        request.isOffline = true;

        await closeFlowAndStopTimeout(tester);

        expect(request.canceledCode, 'm.user');
      });

      testWidgets('closing the flow cancels the request', (tester) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);
        await receiveReady(tester, request);

        await closeFlowAndStopTimeout(tester);

        expect(request.canceledCode, 'm.user');
      });
    });
  }

  group('When the confirmation fails', () {
    Future<_RecordingRequest> openScanConfirmation(WidgetTester tester) async {
      final request = newRequest();
      await pumpEntryPoint(tester, _EntryPoint.deviceList, request);
      await receiveReady(tester, request);
      await receiveScan(tester, request);
      return request;
    }

    Future<void> stopFailing(
      WidgetTester tester,
      _RecordingRequest request,
    ) async {
      request
        ..failsAfterSending = false
        ..afterSending = null;
      await tester.pump(_firstSecretRetry);
      await settleRealIo(tester);
      await tester.pump(_secondSecretRetry);
      await settleRealIo(tester);
    }

    flowTest('a key refreshed meanwhile is not left verified', (tester) async {
      final request = await openScanConfirmation(tester);
      final keyBefore = client.userDeviceKeys[client.userID]!.masterKey!;
      await tester.runAsync(() => keyBefore.setVerified(false, false));
      addTearDown(makeSessionUnverified);
      request
        ..failsAfterSending = true
        ..afterSending = () =>
            client.updateUserDeviceKeys(additionalUsers: {client.userID!});

      await tapAndSettle(tester, 'Yes');
      await settleRealIo(tester);

      final keyAfter = client.userDeviceKeys[client.userID]!.masterKey!;
      expect(keyAfter, isNot(same(keyBefore)));
      expect(keyAfter.directVerified, isFalse);
      final stored = await tester.runAsync(
        () => client.database.getUserDeviceKeys(client),
      );
      expect(stored![client.userID]!.masterKey!.directVerified, isFalse);
      await stopFailing(tester, request);
    });

    flowTest('another identity under the same device id is left alone', (
      tester,
    ) async {
      final request = await openScanConfirmation(tester);
      final deviceKeys = client.userDeviceKeys[client.userID]!.deviceKeys;
      final keyBefore = deviceKeys[_peerDevice]!;
      addTearDown(() => deviceKeys[_peerDevice] = keyBefore);
      keyBefore.setDirectVerified(false);
      final otherKey = DeviceKeys.fromJson({
        ...keyBefore.toJson(),
        'keys': {
          ...keyBefore.keys,
          'ed25519:$_peerDevice': client.fingerprintKey,
        },
      }, client)..setDirectVerified(true);
      request
        ..failsAfterSending = true
        ..afterSending = () async => deviceKeys[_peerDevice] = otherKey;

      await tapAndSettle(tester, 'Yes');

      expect(otherKey.directVerified, isTrue);
      await stopFailing(tester, request);
    });

    flowTest('a request ended meanwhile is not confirmed', (tester) async {
      final request = await openScanConfirmation(tester);
      final answering = network.answering = Completer();
      final confirmation = request.confirmQrScan();
      await receive(tester, request, EventTypes.KeyVerificationCancel, {
        'code': 'm.user',
        'reason': 'closed',
      });
      answering.complete();
      await settleRealIo(tester);

      expect(await confirmation, isFalse);
      expect(request.sentTypes, isEmpty);
    });

    flowTest('a key that cannot be stored does not stop the others', (
      tester,
    ) async {
      final request = await openScanConfirmation(tester);
      final ownKeys = client.userDeviceKeys[client.userID]!;
      final masterKey = ownKeys.masterKey!;
      final unstorableKey = _UnstorableKey(masterKey);
      final deviceKey = ownKeys.deviceKeys[_peerDevice]!
        ..setDirectVerified(false);
      ownKeys.crossSigningKeys[masterKey.publicKey!] = unstorableKey;
      addTearDown(
        () => ownKeys.crossSigningKeys[masterKey.publicKey!] = masterKey,
      );
      request
        ..failsAfterSending = true
        ..afterSending = () async => deviceKey.setDirectVerified(true);

      await tapAndSettle(tester, 'Yes');

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Check your connection'), findsOneWidget);
      expect(unstorableKey.directVerified, isFalse);
      expect(deviceKey.directVerified, isFalse);
      await stopFailing(tester, request);
    });
  });

  group('When the request ends while a send is pending', () {
    flowTest('a confirmation that got through stays verified', (tester) async {
      final request = newRequest();
      await pumpEntryPoint(tester, _EntryPoint.deviceList, request);
      await receiveReady(tester, request);
      await receiveScan(tester, request);
      final confirming = request.sending = Completer();
      await tapAndSettle(tester, 'Yes');
      final cancelling = request.sending = Completer();
      final ending = request.cancelEvenOffline(KeyVerificationCodeEnum.timeout);

      confirming.complete();
      await settleRealIo(tester);
      expect(request.state, KeyVerificationState.done);
      cancelling.complete();
      await settleRealIo(tester);
      await ending;

      expect(request.state, KeyVerificationState.done);
      expect(request.canceled, isFalse);
      expect(find.text('Device verified'), findsOneWidget);
      await tester.pump(_firstSecretRetry);
      await settleRealIo(tester);
      await tester.pump(_secondSecretRetry);
      await settleRealIo(tester);
    });

    flowTest('Yes sends nothing once the request has expired', (tester) async {
      final request = newRequest();
      await pumpEntryPoint(tester, _EntryPoint.deviceList, request);
      await receiveReady(tester, request);
      await receiveScan(tester, request);
      final cancelling = request.sending = Completer();
      await tester.pump(KeyVerificationExtension.requestLifetime);

      await tapAndSettle(tester, 'Yes');

      expect(request.sentTypes, [EventTypes.KeyVerificationCancel]);
      cancelling.complete();
      await settleRealIo(tester);
      expect(request.canceledCode, 'm.timeout');
      expect(find.text('Verification failed'), findsOneWidget);
    });

    flowTest('the comparison sends nothing once the request has expired', (
      tester,
    ) async {
      final request = newRequest();
      await pumpEntryPoint(tester, _EntryPoint.deviceList, request);
      await receiveReady(tester, request);
      final cancelling = request.sending = Completer();
      await tester.pump(KeyVerificationExtension.requestLifetime);

      await tapAndSettle(tester, 'Compare emojis instead');

      expect(request.sentTypes, [EventTypes.KeyVerificationCancel]);
      cancelling.complete();
      await settleRealIo(tester);
      expect(request.canceledCode, 'm.timeout');
    });
  });

  flowTest('speaks of the other person when verifying someone else', (
    tester,
  ) async {
    final ownMasterKey = client.userDeviceKeys[client.userID]!.masterKey!;
    await tester.runAsync(() => ownMasterKey.setVerified(true, false));
    addTearDown(() => ownMasterKey.setVerified(false, false));
    final request = newRequest(
      userId: _otherPerson,
      deviceId: _otherPersonDevice,
    );
    await pumpEntryPoint(tester, _EntryPoint.deviceList, request);
    await receiveReady(tester, request);

    expect(find.byType(TwakeQrCodeView), findsOneWidget);
    expect(find.text('Ask the other person to scan this code.'), findsOne);
    expect(find.textContaining('our other device'), findsNothing);

    await receiveScan(tester, request);

    expect(
      find.text("Does the other person's device show a green check?"),
      findsOneWidget,
    );
    expect(find.text(_confirmTitle), findsNothing);
  });

  group('When verifying someone else in a room', () {
    Future<KeyVerification> openScanConfirmation(WidgetTester tester) async {
      final ownMasterKey = client.userDeviceKeys[client.userID]!.masterKey!;
      await tester.runAsync(() => ownMasterKey.setVerified(true, false));
      addTearDown(() => ownMasterKey.setVerified(false, false));
      final request = KeyVerification(
        encryption: client.encryption!,
        room: Room(id: '!verification:fakeServer.notExisting', client: client),
        userId: _otherPerson,
        deviceId: _otherPersonDevice,
      )..transactionId = _transactionId;
      await pumpEntryPoint(tester, _EntryPoint.deviceList, request);
      await receiveReady(tester, request);
      await receiveScan(tester, request);
      return request;
    }

    flowTest('Yes offline sends nothing and can be tried again', (
      tester,
    ) async {
      final request = await openScanConfirmation(tester);
      final otherKey = client.userDeviceKeys[_otherPerson]!.masterKey!;
      network.isOffline = true;

      await tapAndSettle(tester, 'Yes');

      expect(find.textContaining('Check your connection'), findsOneWidget);
      expect(otherKey.directVerified, isFalse);

      network.isOffline = false;
      await tester.pump(const Duration(seconds: 2));
      await settleRealIo(tester);

      expect(network.sentRoomEvents, isEmpty);
      expect(otherKey.directVerified, isFalse);

      await tapAndSettle(tester, 'Yes');

      expect(network.sentRoomEvents, [EventTypes.KeyVerificationDone]);
      expect(request.state, isNot(KeyVerificationState.confirmQRScan));
      otherKey.setDirectVerified(false);
    });

    flowTest('a server that never answers does not block Yes', (tester) async {
      await openScanConfirmation(tester);
      network.answering = Completer();

      await tapAndSettle(tester, 'Yes');
      await tester.pump(KeyVerificationExtension.serverAnswerLimit);
      await settleRealIo(tester);

      expect(find.textContaining('Check your connection'), findsOneWidget);
      expect(network.sentRoomEvents, isEmpty);
      network.answering = null;
    });

    flowTest('No ends the flow offline', (tester) async {
      final request = await openScanConfirmation(tester);
      network.isOffline = true;

      await tapAndSettle(tester, 'No');

      expect(request.canceledCode, 'm.user');
      expect(find.text('Verification failed'), findsOneWidget);
    });

    flowTest('No tells the other person online', (tester) async {
      final request = await openScanConfirmation(tester);

      await tapAndSettle(tester, 'No');

      expect(network.sentRoomEvents, [EventTypes.KeyVerificationCancel]);
      expect(request.canceledCode, 'm.user');
    });

    flowTest('times out offline', (tester) async {
      final request = await openScanConfirmation(tester);
      network.isOffline = true;

      await tester.pump(KeyVerificationExtension.requestLifetime);
      await settleRealIo(tester);

      expect(request.canceledCode, 'm.timeout');
      expect(find.text('Verification failed'), findsOneWidget);
    });
  });

  testWidgets('keeps the comparison when no code can be made', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: KeyVerificationQrView(
            qrData: null,
            isSelfVerification: true,
            comparesEmojis: true,
            onCompareSas: () async => true,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(TwakeQrCodeView), findsNothing);
    expect(find.text('Compare emojis instead'), findsOneWidget);
  });
}
