import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_list/receive_sharing_intent_mixin.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';

/// Need (PR #4081, thread on receive_sharing_intent_mixin.dart): when no file
/// of a share can be read but the share also carries a text (a link sent with
/// a preview image), the text is shared, as a text shared alone would be. The
/// user is still told the file could not be opened.
class _FakeMatrixState extends Fake implements MatrixState {
  @override
  bool waitForFirstSync = true;

  @override
  Map<String, dynamic>? shareContent;

  List<Map<String, dynamic>?>? _list;

  @override
  List<Map<String, dynamic>?> get shareContentList => _list ?? [];

  @override
  set shareContentList(List<Map<String, dynamic>?>? content) => _list = content;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

class _Host extends StatefulWidget {
  const _Host(this.matrix);

  final MatrixState matrix;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> with ReceiveSharingIntentMixin<_Host> {
  @override
  MatrixState get matrixState => widget.matrix;

  @override
  Widget build(BuildContext context) => const Scaffold();
}

void main() {
  late _FakeMatrixState matrix;

  setUp(() {
    for (final channel in const [
      'com.llfbandit.app_links/messages',
      'com.llfbandit.app_links/events',
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(channel), (_) async => null);
    }
    PlatformInfos.isTestingForIOS = true;
    matrix = _FakeMatrixState();
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton<ResponsiveUtils>(ResponsiveUtils());
    }
  });

  tearDown(() {
    PlatformInfos.isTestingForIOS = false;
    getIt.unregister<ResponsiveUtils>();
  });

  Future<void> receive(
    WidgetTester tester,
    List<SharedMediaFile> entries,
  ) async {
    final stream = StreamController<List<SharedMediaFile>>();
    addTearDown(stream.close);
    ReceiveSharingIntent.setMockValues(
      initialMedia: const [],
      mediaStream: stream.stream,
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          L10n.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: L10n.supportedLocales,
        home: _Host(matrix),
      ),
    );
    final state = tester.state<_HostState>(find.byType(_Host));
    await tester.runAsync(() async {
      await state.setupSharingIntentStreams();
      stream.add(entries);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
  }

  testWidgets('no file can be read but a text came with it: the text is '
      'shared and the user is told', (tester) async {
    await receive(tester, [
      SharedMediaFile(
        path: 'content://provider/preview.jpg',
        type: SharedMediaType.unreadable,
      ),
      SharedMediaFile(
        path: 'look at this https://twake.app',
        type: SharedMediaType.text,
        mimeType: 'text/plain',
      ),
    ]);

    expect(matrix.shareContent, {
      'msgtype': 'm.text',
      'body': 'look at this https://twake.app',
    });
    expect(matrix.shareContentList, isEmpty);
    expect(find.text('1 file could not be opened'), findsOneWidget);
  });

  testWidgets('no file can be read and no text: nothing is shared', (
    tester,
  ) async {
    await receive(tester, [
      SharedMediaFile(
        path: 'content://provider/preview.jpg',
        type: SharedMediaType.unreadable,
      ),
    ]);

    expect(matrix.shareContent, isNull);
    expect(matrix.shareContentList, isEmpty);
  });
}
