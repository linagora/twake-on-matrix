import 'package:dartz/dartz.dart' hide State;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/data/room_notifications/repositories/mobile_notifications_repository_impl.provider.dart';
import 'package:twake_chat/domain/app_state/user_info/get_user_info_state.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/chat_details_page_enum.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_view.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_controller.dart';
import 'package:twake_chat/presentation/model/chat_details/chat_details_page_model.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../utils/accessible_name.dart';
import '../chat_details/room_mobile_notifications/fake_mobile_notifications_repository.dart';

class _NoContacts extends ContactsController {
  @override
  Stream<List<UnifiedContact>> build() => Stream.value(const []);
}

class _Controller extends Fake implements ChatProfileInfoController {
  _Controller({
    required this.isInStack,
    required this.onBack,
    required this.tabController,
  });

  final bool isInStack;
  final VoidCallback onBack;

  @override
  ChatProfileInfo get widget => ChatProfileInfo(
    onBack: onBack,
    onSearch: () {},
    isInStack: isInStack,
    isDraftInfo: false,
  );

  @override
  User? get user => null;

  @override
  Room? get room => null;

  @override
  PresentationContact? get presentationContact => const PresentationContact(
    matrixId: '@bob:example.org',
    displayName: 'Bob',
  );

  @override
  ScrollPhysics getScrollPhysics() => const NeverScrollableScrollPhysics();

  @override
  final nestedScrollViewState = GlobalKey<NestedScrollViewState>();

  @override
  final userInfoNotifier = ValueNotifier<Either<Failure, Success>>(
    Right(GettingUserInfo()),
  );

  @override
  final isBlockedUser = ValueNotifier(false);

  @override
  final blockUserLoadingNotifier = ValueNotifier<bool?>(null);

  @override
  List<ChatDetailsPage> get tabList => const [];

  @override
  final TabController? tabController;

  @override
  List<ChatDetailsPageModel> sharedPages() => const [];

  @override
  void onUnblockUser() {}

  @override
  void onBlockUser() {}

  @override
  void handleOnMessage() {}

  @override
  void handleOnSearch() {}

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_Controller';
}

Future<int> _pump(WidgetTester tester, {required bool isInStack}) async {
  var backs = 0;
  final tabs = TabController(length: 0, vsync: tester);
  addTearDown(tabs.dispose);
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        contactsControllerProvider.overrideWith(_NoContacts.new),
        mobileNotificationsRepositoryProvider.overrideWithValue(
          FakeMobileNotificationsRepository(),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: ChatProfileInfoView(
          _Controller(
            isInStack: isInStack,
            onBack: () => backs++,
            tabController: tabs,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  return backs;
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
