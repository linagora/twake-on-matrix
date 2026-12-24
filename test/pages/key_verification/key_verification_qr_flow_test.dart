import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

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
import 'package:twake_chat/widgets/qr_code_scanner/zxing_qr_code_scanner.provider.dart';
import 'package:twake_chat/widgets/qr_code_scanner/qr_code_scanner.dart';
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
  KeyVerificationMethod.qrScan,
};

const _scanLabel = "Scan the other device's code";
const _scannedTitle = 'Code scanned successfully';

const _displayerMethods = [
  EventTypes.Sas,
  EventTypes.QRShow,
  EventTypes.Reciprocate,
];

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

class _FakeScanner implements QrCodeScanner {
  ValueChanged<Uint8List>? onCode;
  ValueChanged<QrCameraFailure>? onFailure;
  bool isCameraOn = false;

  @override
  Widget buildCamera({
    required ValueChanged<Uint8List> onCode,
    required ValueChanged<QrCameraFailure> onFailure,
  }) {
    this.onCode = onCode;
    this.onFailure = onFailure;
    return _FakeCamera(scanner: this);
  }
}

class _FakeCamera extends StatefulWidget {
  final _FakeScanner scanner;

  const _FakeCamera({required this.scanner});

  @override
  State<_FakeCamera> createState() => _FakeCameraState();
}

class _FakeCameraState extends State<_FakeCamera> {
  @override
  void initState() {
    super.initState();
    widget.scanner.isCameraOn = true;
  }

  @override
  void dispose() {
    widget.scanner.isCameraOn = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

class _ScannedRequest extends _RecordingRequest {
  _ScannedRequest({required super.encryption, required super.userId});

  @override
  KeyVerificationState get state => KeyVerificationState.showQRSuccess;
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
  late _FakeScanner scanner;
  late DeviceKeys listedSession;

  void makeSessionUnverified() {
    final devices = client.userDeviceKeys[client.userID]!.deviceKeys;
    final session = devices[client.deviceID]!;
    devices[client.deviceID!] = DeviceKeys.fromJson({
      ...session.toJson(),
      'keys': {
        ...session.keys,
        'ed25519:${client.deviceID}': client.fingerprintKey,
      },
      'signatures': <String, dynamic>{},
    }, client)..setDirectVerified(session.directVerified);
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
    listedSession =
        client.userDeviceKeys[client.userID]!.deviceKeys[client.deviceID]!;
    makeSessionUnverified();
  });

  setUp(() {
    client.verificationMethods = _allMethods;
    network
      ..isOffline = false
      ..answering = null
      ..sentRoomEvents.clear();
    scanner = _FakeScanner();
  });

  Uint8List keyBytes(SignableKey key) =>
      base64.decode(base64.normalize(key.ed25519Key!));

  Uint8List codeWith({
    required int mode,
    required List<int> firstKey,
    required List<int> secondKey,
    String transactionId = _transactionId,
  }) {
    final transaction = utf8.encode(transactionId);
    return Uint8List.fromList([
      ...ascii.encode(KeyVerification.prefix),
      KeyVerification.version,
      mode,
      0,
      transaction.length,
      ...transaction,
      ...firstKey,
      ...secondKey,
      ...List.filled(11, 0xFF),
    ]);
  }

  Uint8List codeOfTrustedPeer({
    String transactionId = _transactionId,
    int mode = 1,
  }) {
    final ownKeys = client.userDeviceKeys[client.userID]!;
    return codeWith(
      mode: mode,
      firstKey: keyBytes(ownKeys.masterKey!),
      secondKey: keyBytes(ownKeys.deviceKeys[client.deviceID]!),
      transactionId: transactionId,
    );
  }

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
            qrCodeScannerProvider.overrideWithValue(scanner),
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

  Future<_RecordingRequest> openCamera(
    WidgetTester tester,
    _EntryPoint entryPoint,
  ) async {
    final request = newRequest();
    await pumpEntryPoint(tester, entryPoint, request);
    await receiveReady(tester, request, _displayerMethods);
    await tester.tap(find.text(_scanLabel));
    await tester.pump();
    expect(scanner.isCameraOn, isTrue);
    return request;
  }

  Future<void> scan(WidgetTester tester, List<int> code) async {
    scanner.onCode!(Uint8List.fromList(code));
    await settleRealIo(tester);
  }

  Future<void> trustOwnIdentity(WidgetTester tester) async {
    final ownMasterKey = client.userDeviceKeys[client.userID]!.masterKey!;
    await tester.runAsync(() => ownMasterKey.setVerified(true, false));
    addTearDown(() => ownMasterKey.setVerified(false, false));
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

      flowTest('offers both directions to a peer that shows and scans', (
        tester,
      ) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);

        await receiveReady(tester, request, [
          ..._displayerMethods,
          EventTypes.QRScan,
        ]);

        expect(find.byType(TwakeQrCodeView), findsOneWidget);
        expect(find.text(_scanLabel), findsOneWidget);
        expect(find.text('Compare emojis instead'), findsOneWidget);
        expect(scanner.isCameraOn, isFalse);
      });

      flowTest('offers no scan to a peer that cannot show a code', (
        tester,
      ) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);

        await receiveReady(tester, request);

        expect(find.byType(TwakeQrCodeView), findsOneWidget);
        expect(find.text(_scanLabel), findsNothing);
      });

      flowTest('shows no code to a peer that cannot scan it', (tester) async {
        final request = newRequest();
        await pumpEntryPoint(tester, entryPoint, request);

        await receiveReady(tester, request, _displayerMethods);

        expect(find.byType(TwakeQrCodeView), findsNothing);
        expect(find.text(_scanLabel), findsOneWidget);
        expect(find.text('Compare emojis instead'), findsOneWidget);
      });

      flowTest('a valid scan waits for the other device before success', (
        tester,
      ) async {
        final request = await openCamera(tester, entryPoint);

        await scan(tester, codeOfTrustedPeer());

        expect(scanner.isCameraOn, isFalse);
        expect(request.sentTypes, [EventTypes.KeyVerificationStart]);
        expect(find.text(_scannedTitle), findsOneWidget);
        expect(find.byIcon(Icons.check_circle), findsOneWidget);
        expect(find.text('Device verified'), findsNothing);

        await receive(tester, request, EventTypes.KeyVerificationDone, {});

        expect(request.state, KeyVerificationState.done);
        expect(find.text(_scannedTitle), findsNothing);
        expect(find.text('Device verified'), findsOneWidget);

        await tester.pump(_firstSecretRetry);
        await settleRealIo(tester);
        await tester.pump(_secondSecretRetry);
      });

      flowTest('a No on the other device ends a scanned flow', (tester) async {
        final masterKey = client.userDeviceKeys[client.userID]!.masterKey!;
        await tester.runAsync(() => masterKey.setVerified(false, false));
        final request = await openCamera(tester, entryPoint);
        await scan(tester, codeOfTrustedPeer());

        await receive(tester, request, EventTypes.KeyVerificationCancel, {
          'code': 'm.user',
          'reason': 'refused',
        });

        expect(find.text('Verification failed'), findsOneWidget);
        expect(find.text('Device verified'), findsNothing);
        expect(masterKey.directVerified, isFalse);

        await tester.pump(_firstSecretRetry);
        await settleRealIo(tester);
        await tester.pump(_secondSecretRetry);
      });

      flowTest('an unrelated code keeps the request and the camera', (
        tester,
      ) async {
        final request = await openCamera(tester, entryPoint);

        await scan(tester, utf8.encode('https://example.com/#/login'));

        expect(find.textContaining("isn't a verification code"), findsOne);
        expect(scanner.isCameraOn, isTrue);
        expect(request.state, KeyVerificationState.askChoice);
        expect(request.sentTypes, isEmpty);
      });

      for (final (name, code) in [
        ('another request', () => codeOfTrustedPeer(transactionId: 'other')),
        ('an unknown mode', () => codeOfTrustedPeer(mode: 9)),
        ('a truncated', () => codeOfTrustedPeer().sublist(0, 20)),
      ]) {
        flowTest('the code of $name fails the request', (tester) async {
          final request = await openCamera(tester, entryPoint);

          await scan(tester, code());

          expect(request.canceledCode, 'm.invalid_key');
          expect(request.sentTypes, [EventTypes.KeyVerificationCancel]);
          expect(scanner.isCameraOn, isFalse);
          expect(find.text('Verification failed'), findsOneWidget);
          expect(find.text(_scannedTitle), findsNothing);
        });
      }

      for (final (failure, message) in [
        (QrCameraFailure.permissionDenied, 'Camera access is off'),
        (QrCameraFailure.unavailable, "The camera isn't available"),
      ]) {
        flowTest('keeps the other options with a ${failure.name} camera', (
          tester,
        ) async {
          final request = await openCamera(tester, entryPoint);

          scanner.onFailure!(failure);
          await tester.pump();

          expect(find.textContaining(message), findsOneWidget);
          expect(scanner.isCameraOn, isFalse);
          expect(request.state, KeyVerificationState.askChoice);

          await tapAndSettle(tester, 'Compare emojis instead');
          expect(request.sentTypes, [EventTypes.KeyVerificationStart]);
        });
      }

      for (final (name, goBack) in <(String, WidgetTesterCallback)>[
        ('Back', (tester) => tester.tap(find.text('Back'))),
        ('the system back', (tester) => tester.binding.handlePopRoute()),
      ]) {
        flowTest('$name stops the camera and keeps the request', (
          tester,
        ) async {
          final request = await openCamera(tester, entryPoint);

          await goBack(tester);
          await tester.pump();

          expect(scanner.isCameraOn, isFalse);
          expect(find.text(_scanLabel), findsOneWidget);
          expect(request.state, KeyVerificationState.askChoice);
          expect(request.sentTypes, isEmpty);
        });
      }

      flowTest('a damaged code ends the flow offline', (tester) async {
        final request = await openCamera(tester, entryPoint);
        request.isOffline = true;

        await scan(tester, codeOfTrustedPeer(mode: 9));

        expect(request.canceledCode, 'm.invalid_key');
        expect(scanner.isCameraOn, isFalse);
        expect(find.text('Verification failed'), findsOneWidget);
      });

      flowTest('a scan offline says so and can be tried again', (tester) async {
        final request = await openCamera(tester, entryPoint);
        network.isOffline = true;

        await scan(tester, codeOfTrustedPeer());

        expect(find.textContaining('Check your connection'), findsOneWidget);
        expect(scanner.isCameraOn, isFalse);
        expect(request.sentTypes, isEmpty);
        expect(request.state, KeyVerificationState.askChoice);

        network.isOffline = false;
        await tester.tap(find.text(_scanLabel));
        await tester.pump();
        expect(find.textContaining('Check your connection'), findsNothing);
        await scan(tester, codeOfTrustedPeer());

        expect(request.sentTypes, [EventTypes.KeyVerificationStart]);
        expect(find.text(_scannedTitle), findsOneWidget);
        await tester.pump(_firstSecretRetry);
        await settleRealIo(tester);
        await tester.pump(_secondSecretRetry);
      });

      flowTest('a scan that cannot be sent leaves no key verified', (
        tester,
      ) async {
        final masterKey = client.userDeviceKeys[client.userID]!.masterKey!;
        await tester.runAsync(() => masterKey.setVerified(false, false));
        final request = await openCamera(tester, entryPoint);
        request.isOffline = true;

        await scan(tester, codeOfTrustedPeer());

        expect(masterKey.directVerified, isFalse);
        expect(find.text('Verification failed'), findsOneWidget);
        await tester.pump(_firstSecretRetry);
        await settleRealIo(tester);
        await tester.pump(_secondSecretRetry);
      });

      flowTest('the system back waits for the check of a scanned code', (
        tester,
      ) async {
        final request = await openCamera(tester, entryPoint);
        final answering = network.answering = Completer();
        scanner.onCode!(codeOfTrustedPeer());
        await tester.pump();

        await tester.binding.handlePopRoute();
        await tester.pump();

        expect(find.text('Compare emojis instead'), findsNothing);
        expect(request.sentTypes, isEmpty);

        answering.complete();
        await settleRealIo(tester);
        expect(request.sentTypes, [EventTypes.KeyVerificationStart]);
        expect(find.text(_scannedTitle), findsOneWidget);
        await tester.pump(_firstSecretRetry);
        await settleRealIo(tester);
        await tester.pump(_secondSecretRetry);
      });

      flowTest('an unanswered check never closes a newer camera', (
        tester,
      ) async {
        await openCamera(tester, entryPoint);
        final answering = network.answering = Completer();
        scanner.onCode!(codeOfTrustedPeer());
        await tester.pump();
        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.tap(find.text(_scanLabel), warnIfMissed: false);
        await tester.pump();
        final hasNewCamera = scanner.isCameraOn;

        await tester.pump(KeyVerificationExtension.serverAnswerLimit);
        await tester.pump();

        expect(scanner.isCameraOn, hasNewCamera);
        expect(find.textContaining('Check your connection'), findsOneWidget);
        answering.complete();
        await settleRealIo(tester);
      });

      flowTest('a last step that cannot be sent leaves no key verified', (
        tester,
      ) async {
        final masterKey = client.userDeviceKeys[client.userID]!.masterKey!;
        await tester.runAsync(() => masterKey.setVerified(false, false));
        final request = await openCamera(tester, entryPoint);
        await scan(tester, codeOfTrustedPeer());
        expect(masterKey.directVerified, isTrue);
        request.afterSending = () async {
          request.afterSending = null;
          throw Exception('offline');
        };

        await receive(tester, request, EventTypes.KeyVerificationDone, {});
        await settleRealIo(tester);

        expect(find.text('Verification failed'), findsOneWidget);
        expect(masterKey.directVerified, isFalse);
        await tester.pump(_firstSecretRetry);
        await settleRealIo(tester);
        await tester.pump(_secondSecretRetry);
      });

      testWidgets('closing after a last step sent offline leaves no trust', (
        tester,
      ) async {
        final masterKey = client.userDeviceKeys[client.userID]!.masterKey!;
        await tester.runAsync(() => masterKey.setVerified(false, false));
        final request = await openCamera(tester, entryPoint);
        await scan(tester, codeOfTrustedPeer());
        request.isOffline = true;
        await receive(tester, request, EventTypes.KeyVerificationDone, {});
        expect(tester.takeException(), isNotNull);

        await closeFlowAndStopTimeout(tester);

        expect(request.state, KeyVerificationState.error);
        expect(masterKey.directVerified, isFalse);
        await tester.pump(_firstSecretRetry);
        await settleRealIo(tester);
        await tester.pump(_secondSecretRetry);
      });

      flowTest('a remote cancel while scanning stops the camera', (
        tester,
      ) async {
        final request = await openCamera(tester, entryPoint);

        await receive(tester, request, EventTypes.KeyVerificationCancel, {
          'code': 'm.user',
          'reason': 'closed',
        });

        expect(scanner.isCameraOn, isFalse);
        expect(find.text('Verification failed'), findsOneWidget);
      });

      flowTest('an unfinished scan times out', (tester) async {
        final request = await openCamera(tester, entryPoint);

        await tester.pump(KeyVerificationExtension.requestLifetime);
        await settleRealIo(tester);

        expect(request.canceledCode, 'm.timeout');
        expect(scanner.isCameraOn, isFalse);
        expect(find.text('Verification failed'), findsOneWidget);
      });

      testWidgets('closing while scanning cancels and stops the camera', (
        tester,
      ) async {
        final request = await openCamera(tester, entryPoint);

        await tester.tapAt(const Offset(200, 20));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await settleRealIo(tester);

        expect(request.canceledCode, 'm.user');
        expect(scanner.isCameraOn, isFalse);
      });

      testWidgets('closing during the check of a code sends no scan', (
        tester,
      ) async {
        final request = await openCamera(tester, entryPoint);
        final masterKey = client.userDeviceKeys[client.userID]!.masterKey!
          ..setDirectVerified(false);
        final answering = network.answering = Completer();
        scanner.onCode!(codeOfTrustedPeer());
        await tester.pump();

        await tester.tapAt(const Offset(200, 20));
        await tester.pump();
        answering.complete();
        await settleRealIo(tester);

        expect(find.text('Verification failed'), findsNothing);
        await tester.pump(const Duration(seconds: 1));
        await settleRealIo(tester);
        expect(request.sentTypes, [EventTypes.KeyVerificationCancel]);
        expect(request.canceledCode, 'm.user');
        expect(masterKey.directVerified, isFalse);
        await tester.pump(_firstSecretRetry);
        await settleRealIo(tester);
        await tester.pump(_secondSecretRetry);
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
    await trustOwnIdentity(tester);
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

  group('A scanned code is validated', () {
    SignableKey ownMasterKey() =>
        client.userDeviceKeys[client.userID]!.masterKey!;
    SignableKey ownSessionKey() =>
        client.userDeviceKeys[client.userID]!.deviceKeys[client.deviceID]!;
    SignableKey peerDeviceKey() =>
        client.userDeviceKeys[client.userID]!.deviceKeys[_peerDevice]!;
    SignableKey otherMasterKey() =>
        client.userDeviceKeys[_otherPerson]!.masterKey!;

    Future<_RecordingRequest> scanWith(
      WidgetTester tester,
      Uint8List code, {
      required bool isSelfVerification,
      required bool trustsOwnIdentity,
    }) async {
      final comparedKeys = [ownMasterKey(), peerDeviceKey(), otherMasterKey()];
      for (final key in comparedKeys) {
        key.setDirectVerified(false);
        addTearDown(() => key.setDirectVerified(false));
      }
      ownMasterKey().setDirectVerified(trustsOwnIdentity);
      final request = isSelfVerification
          ? newRequest()
          : newRequest(userId: _otherPerson, deviceId: _otherPersonDevice);
      await pumpEntryPoint(tester, _EntryPoint.deviceList, request);
      await receiveReady(tester, request, _displayerMethods);
      await tester.tap(find.text(_scanLabel));
      await tester.pump();
      await scan(tester, code);
      return request;
    }

    Future<void> stopSecretRetries(WidgetTester tester) async {
      await tester.pump(_firstSecretRetry);
      await settleRealIo(tester);
      await tester.pump(_secondSecretRetry);
    }

    for (final (mode, isSelf, trustsOwn, keys, verifiedKey)
        in <
          (
            int,
            bool,
            bool,
            (SignableKey, SignableKey) Function(),
            SignableKey Function(),
          )
        >[
          (
            0x00,
            false,
            true,
            () => (otherMasterKey(), ownMasterKey()),
            otherMasterKey,
          ),
          (
            0x01,
            true,
            false,
            () => (ownMasterKey(), ownSessionKey()),
            ownMasterKey,
          ),
          (
            0x02,
            true,
            true,
            () => (peerDeviceKey(), ownMasterKey()),
            peerDeviceKey,
          ),
        ]) {
      flowTest('mode $mode accepts the expected code', (tester) async {
        final (first, second) = keys();
        final request = await scanWith(
          tester,
          codeWith(
            mode: mode,
            firstKey: keyBytes(first),
            secondKey: keyBytes(second),
          ),
          isSelfVerification: isSelf,
          trustsOwnIdentity: trustsOwn,
        );

        expect(request.sentTypes, [EventTypes.KeyVerificationStart]);
        expect(verifiedKey().directVerified, isTrue);
        expect(find.text(_scannedTitle), findsOneWidget);
        await stopSecretRetries(tester);
      });

      for (final altered in ['first', 'second']) {
        flowTest('mode $mode refuses an altered $altered key', (tester) async {
          final (first, second) = keys();
          final unexpected = List.filled(32, 0x42);
          final request = await scanWith(
            tester,
            codeWith(
              mode: mode,
              firstKey: altered == 'first' ? unexpected : keyBytes(first),
              secondKey: altered == 'second' ? unexpected : keyBytes(second),
            ),
            isSelfVerification: isSelf,
            trustsOwnIdentity: trustsOwn,
          );

          expect(request.sentTypes, [EventTypes.KeyVerificationCancel]);
          expect(request.canceledCode, 'm.invalid_key');
          expect(verifiedKey().directVerified, isFalse);
          expect(find.text('Verification failed'), findsOneWidget);
          await stopSecretRetries(tester);
        });
      }

      flowTest('mode $mode refuses the other kind of request', (tester) async {
        final (first, second) = keys();
        final request = await scanWith(
          tester,
          codeWith(
            mode: mode,
            firstKey: keyBytes(mode == 0x00 ? ownMasterKey() : first),
            secondKey: keyBytes(second),
          ),
          isSelfVerification: !isSelf,
          trustsOwnIdentity: true,
        );

        expect(request.sentTypes, [EventTypes.KeyVerificationCancel]);
        expect(request.canceledCode, 'm.invalid_key');
        await stopSecretRetries(tester);
      });
    }

    flowTest('against the key of this session', (tester) async {
      final devices = client.userDeviceKeys[client.userID]!.deviceKeys;
      final session = devices[client.deviceID]!;
      addTearDown(() => devices[client.deviceID!] = session);
      final listedKey = devices[client.deviceID!] = DeviceKeys.fromJson({
        ...session.toJson(),
        'keys': {
          ...session.keys,
          'ed25519:${client.deviceID}': peerDeviceKey().ed25519Key,
        },
      }, client);

      final request = await scanWith(
        tester,
        codeWith(
          mode: 0x01,
          firstKey: keyBytes(ownMasterKey()),
          secondKey: keyBytes(listedKey),
        ),
        isSelfVerification: true,
        trustsOwnIdentity: false,
      );

      expect(request.sentTypes, [EventTypes.KeyVerificationCancel]);
      expect(ownMasterKey().directVerified, isFalse);
      await stopSecretRetries(tester);
    });
  });

  group('On a session that is already verified', () {
    const secrets = [
      EventTypes.CrossSigningSelfSigning,
      EventTypes.CrossSigningUserSigning,
    ];

    Future<void> openChoice(WidgetTester tester) async {
      await trustOwnIdentity(tester);
      final devices = client.userDeviceKeys[client.userID]!.deviceKeys;
      final unverified = devices[client.deviceID]!;
      devices[client.deviceID!] = listedSession;
      addTearDown(() => devices[client.deviceID!] = unverified);
      expect(client.isUnknownSession, isFalse);
      expect(client.encryption!.crossSigning.enabled, isTrue);
      final request = newRequest();
      await pumpEntryPoint(tester, _EntryPoint.deviceList, request);
      await receiveReady(tester, request, _displayerMethods);
      await settleRealIo(tester);
    }

    flowTest('offers no scan without the signing secrets', (tester) async {
      await openChoice(tester);

      expect(find.text(_scanLabel), findsNothing);
      expect(find.text('Compare emojis instead'), findsOneWidget);
    });

    flowTest('offers the scan with the signing secrets', (tester) async {
      await tester.runAsync(() async {
        for (final type in secrets) {
          final encrypted =
              client.accountData[type]!.content['encrypted']! as Map;
          final keyId = client.encryption!.ssss.keyIdsFromType(type)!.first;
          await client.database.storeSSSSCache(
            type,
            keyId,
            encrypted[keyId]['ciphertext'] as String,
            'secret',
          );
        }
      });
      addTearDown(client.encryption!.ssss.clearCache);
      await openChoice(tester);

      expect(find.text(_scanLabel), findsOneWidget);
    });
  });

  flowTest('scans the code of another person', (tester) async {
    await trustOwnIdentity(tester);
    final request = newRequest(
      userId: _otherPerson,
      deviceId: _otherPersonDevice,
    );
    await pumpEntryPoint(tester, _EntryPoint.deviceList, request);
    await receiveReady(tester, request, _displayerMethods);

    const instruction =
        "Point the camera at the code on the other person's device.";
    expect(find.text(instruction), findsOneWidget);

    await tester.tap(find.text(_scanLabel));
    await tester.pump();
    expect(find.text(instruction), findsOneWidget);

    await scan(tester, utf8.encode('https://example.com'));
    expect(
      find.textContaining("shown on the other person's device"),
      findsOneWidget,
    );
    expect(find.textContaining('our other device'), findsNothing);
  });

  flowTest('asks the other person to confirm the scan', (tester) async {
    final request = _ScannedRequest(
      encryption: client.encryption!,
      userId: _otherPerson,
    );
    await pumpEntryPoint(tester, _EntryPoint.deviceList, request);

    expect(find.text(_scannedTitle), findsOneWidget);
    expect(
      find.text('Ask the other person to confirm on their device.'),
      findsOneWidget,
    );
    expect(find.textContaining('our other device'), findsNothing);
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
            onScan: null,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(TwakeQrCodeView), findsNothing);
    expect(find.text('Compare emojis instead'), findsOneWidget);
  });
}
