import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_list/receive_sharing_intent_mixin.dart';
import 'package:twake_chat/widgets/matrix.dart';

/// What the app holds once a share is handed to it.
class FakeMatrixState extends Fake implements MatrixState {
  @override
  bool waitForFirstSync = true;

  /// Every non-empty share handed to the app, in order.
  final handed = <Object>[];

  Map<String, dynamic>? _content;

  @override
  Map<String, dynamic>? get shareContent => _content;

  @override
  set shareContent(Map<String, dynamic>? content) {
    _content = content;
    if (content != null) handed.add(content);
  }

  List<Map<String, dynamic>?>? _list;

  @override
  List<Map<String, dynamic>?> get shareContentList => _list ?? [];

  @override
  set shareContentList(List<Map<String, dynamic>?>? content) {
    _list = content;
    if (content != null) handed.add(content);
  }

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      'FakeMatrixState';
}

class SharingHost extends StatefulWidget {
  const SharingHost(this.matrix, {super.key});

  final MatrixState matrix;

  @override
  State<SharingHost> createState() => SharingHostState();
}

class SharingHostState extends State<SharingHost>
    with ReceiveSharingIntentMixin<SharingHost> {
  @override
  MatrixState get matrixState => widget.matrix;

  @override
  Widget build(BuildContext context) => const Scaffold();
}

/// The `app_links` plugin answers "nothing" on its channels.
void mockAppLinksChannels() {
  for (final channel in const [
    'com.llfbandit.app_links/messages',
    'com.llfbandit.app_links/events',
  ]) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(MethodChannel(channel), (_) async => null);
  }
}

Future<SharingHostState> pumpSharingHost(
  WidgetTester tester,
  MatrixState matrix,
) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [
        L10n.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: L10n.supportedLocales,
      home: SharingHost(matrix),
    ),
  );
  return tester.state<SharingHostState>(find.byType(SharingHost));
}
