import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/assign_roles_member_picker/selected_user_notifier.dart';
import 'package:twake_chat/pages/chat_details/chat_details.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/chat_details_page_enum.dart';
import 'package:twake_chat/pages/chat_details/chat_details_view.dart';
import 'package:twake_chat/presentation/model/chat_details/chat_details_page_model.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../utils/accessible_name.dart';

class _Client extends Fake implements Client {
  @override
  String? get userID => '@me:example.com';
}

// A group the user may not edit, so that the screen shows its read-only
// header with the back control and the "more" menu.
class _Room extends Fake implements Room {
  @override
  final id = '!group:example.com';

  @override
  final onUpdate = CachedStreamController<String>();

  @override
  Client get client => _Client();

  @override
  bool get isSpace => false;

  @override
  StrippedStateEvent? getState(String type, [String stateKey = '']) => null;

  @override
  PowerLevel get ownPowerLevel => PowerLevel(0);

  @override
  Uri? get avatar => null;

  @override
  String getLocalizedDisplayname([MatrixLocalizations? i18n]) => 'Team';

  @override
  String get topic => '';

  @override
  RoomSummary get summary => RoomSummary.fromJson({});
}

class _Controller extends Fake implements ChatDetailsController {
  _Controller({
    required this.isInStack,
    required this.onClose,
    required this.tabController,
  });

  final bool isInStack;
  final VoidCallback onClose;

  @override
  final _Room room = _Room();

  @override
  final TabController? tabController;

  @override
  ChatDetails get widget => ChatDetails(
    roomId: '!group:example.com',
    isInStack: isInStack,
    closeRightColumn: onClose,
  );

  @override
  final nestedScrollViewState = GlobalKey<NestedScrollViewState>();

  @override
  final removeUsersChangeNotifier = SelectedUsersMapChangeNotifier();

  @override
  final muteNotifier = ValueNotifier<PushRuleState>(PushRuleState.notify);

  @override
  void onToggleNotification() {}

  @override
  void onTapSearch() {}

  @override
  void onTapMessage() {}

  @override
  Future<void> onTapShareLink() async {}

  @override
  List<ChatDetailsPage> get tabList => const [];

  @override
  List<ChatDetailsPageModel> sharedPages() => const [];

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_Controller';
}

Future<void> _pump(WidgetTester tester, {required bool isInStack}) async {
  tester.view.physicalSize = const Size(560, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final tabs = TabController(length: 0, vsync: tester);
  addTearDown(tabs.dispose);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: ChatDetailsView(
          _Controller(
            isInStack: isInStack,
            onClose: () {},
            tabController: tabs,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(
    () => GetIt.instance.registerSingleton<ResponsiveUtils>(ResponsiveUtils()),
  );
  tearDownAll(GetIt.instance.reset);

  testWidgets('inside a stack, the leading control is a button named "Back"', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, isInStack: true);

    final back = byAccessibleName('Back');
    expect(back, findsOneWidget);
    expect(isActivatableButton(back.evaluate().single), isTrue);
    handle.dispose();
  });

  testWidgets('outside a stack, the leading cross is a button named "Close"', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, isInStack: false);

    final close = byAccessibleName('Close');
    expect(close, findsOneWidget);
    expect(isActivatableButton(close.evaluate().single), isTrue);
    handle.dispose();
  });
}
