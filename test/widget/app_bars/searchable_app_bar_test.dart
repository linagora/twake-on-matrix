import 'package:twake_chat/pages/forward/forward_view_style.dart';
import 'package:twake_chat/pages/new_group/contacts_selection_view_style.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/app_bars/searchable_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

final getIt = GetIt.instance;

void main() {
  final searchModeNotifier = ValueNotifier(false);
  late TextEditingController textEditingController;
  final clearTooltip = lookupL10n(const Locale('en')).clear;

  Widget makeTestableAppBar({
    bool isFullScreen = true,
    bool displayBackButton = true,
    bool isSearchModeEnabled = false,
    double Function(BuildContext context)? toolbarHeight,
  }) {
    searchModeNotifier.value = isSearchModeEnabled;
    getIt.registerSingleton(ResponsiveUtils());

    return MaterialApp(
      theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Builder(
        builder: (context) {
          return Scaffold(
            appBar: PreferredSize(
              preferredSize: ForwardViewStyle.maxPreferredSize(context),
              child: SearchableAppBar(
                toolbarHeight: toolbarHeight?.call(context),
                searchModeNotifier: searchModeNotifier,
                title: "Title",
                hintText: "Hint",
                focusNode: FocusNode(),
                textEditingController: textEditingController,
                openSearchBar: () => searchModeNotifier.value = true,
                closeSearchBar: () => searchModeNotifier.value = false,
                isFullScreen: isFullScreen,
                displayBackButton: displayBackButton,
              ),
            ),
            body: const Center(child: CircularProgressIndicator()),
          );
        },
      ),
    );
  }

  setUp(() {
    getIt.reset();
    textEditingController = TextEditingController();
  });

  tearDown(() => textEditingController.dispose());

  group("fullscreen = false", () {
    testWidgets("Display title and search button", (widgetTester) async {
      await widgetTester.pumpWidget(makeTestableAppBar(isFullScreen: false));

      expect(find.text("Title"), findsOneWidget);
      expect(find.text("Hint"), findsOneWidget);
      expect(find.byIcon(Icons.search), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back_ios), findsNothing);
    });

    testWidgets("Still one textfield when clicking on title", (
      widgetTester,
    ) async {
      await widgetTester.pumpWidget(makeTestableAppBar(isFullScreen: false));

      await widgetTester.tap(find.text("Title"), warnIfMissed: false);
      await widgetTester.pump();

      expect(find.byType(TextField), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);
      expect(find.byIcon(Icons.search), findsOneWidget);
    });

    testWidgets("Display back button remove back button", (widgetTester) async {
      await widgetTester.pumpWidget(
        makeTestableAppBar(isFullScreen: false, displayBackButton: false),
      );

      expect(find.byType(TextField), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.byIcon(Icons.search), findsOneWidget);
    });

    testWidgets("Hide the clear button when the search text is empty", (
      widgetTester,
    ) async {
      await widgetTester.pumpWidget(makeTestableAppBar(isFullScreen: false));

      expect(find.byTooltip(clearTooltip), findsNothing);
    });

    testWidgets("Clear button empties the search text", (widgetTester) async {
      // The dialog toolbar height only applies at tablet width and above.
      widgetTester.view.devicePixelRatio = 1.0;
      widgetTester.view.physicalSize = const Size(1280, 800);
      addTearDown(widgetTester.view.reset);
      await widgetTester.pumpWidget(
        makeTestableAppBar(
          isFullScreen: false,
          toolbarHeight: ContactsSelectionViewStyle.maxToolbarHeight,
        ),
      );

      textEditingController.text = "Search text";
      await widgetTester.pump();
      expect(find.byTooltip(clearTooltip), findsOneWidget);

      await widgetTester.tap(find.byTooltip(clearTooltip));
      await widgetTester.pump();

      expect(textEditingController.text, isEmpty);
      expect(find.byTooltip(clearTooltip), findsNothing);
    });
  });

  group("fullscreen = true", () {
    testWidgets("Display title and search button (searchMode disabled)", (
      widgetTester,
    ) async {
      await widgetTester.pumpWidget(makeTestableAppBar());

      expect(find.text("Title"), findsOneWidget);
      expect(find.text("Hint"), findsNothing);
      expect(find.byType(LinagoraSearchBar), findsNothing);
      expect(find.byIcon(Icons.arrow_back_ios), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing);
    });

    testWidgets(
      "Still one textfield when clicking on title (searchMode enabled and search text is empty)",
      (widgetTester) async {
        await widgetTester.pumpWidget(makeTestableAppBar());

        await widgetTester.tap(find.byIcon(Icons.search));
        await widgetTester.pump();

        expect(find.text("Title"), findsNothing);
        expect(find.text("Hint"), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        expect(find.byType(LinagoraSearchBar), findsOneWidget);
        expect(find.byIcon(Icons.close), findsNothing);
      },
    );

    testWidgets(
      "Still one textfield when clicking on title (searchMode enabled and search text is not empty)",
      (widgetTester) async {
        await widgetTester.pumpWidget(makeTestableAppBar());

        await widgetTester.tap(find.byIcon(Icons.search));
        textEditingController.text = "Search text";
        await widgetTester.pump();

        expect(find.text("Title"), findsNothing);
        expect(find.text("Hint"), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        expect(find.byType(LinagoraSearchBar), findsOneWidget);
        expect(find.byTooltip('Close'), findsOneWidget);
        expect(find.byIcon(Icons.close), findsOneWidget);
      },
    );

    testWidgets(
      "Display title and search button when turning search mode off",
      (widgetTester) async {
        await widgetTester.pumpWidget(
          makeTestableAppBar(isSearchModeEnabled: true),
        );
        textEditingController.text = "Search text";
        await widgetTester.pump();

        await widgetTester.tap(find.byIcon(Icons.close));
        await widgetTester.pump();

        expect(find.text("Title"), findsOneWidget);
        expect(find.text("Hint"), findsNothing);
        expect(find.byType(LinagoraSearchBar), findsNothing);
        expect(find.byIcon(Icons.close), findsNothing);
        expect(find.byIcon(Icons.arrow_back_ios), findsOneWidget);
      },
    );

    testWidgets("change displayBackButton does nothing", (widgetTester) async {
      await widgetTester.pumpWidget(
        makeTestableAppBar(displayBackButton: false),
      );

      expect(find.text("Title"), findsOneWidget);
      expect(find.text("Hint"), findsNothing);
      expect(find.byType(LinagoraSearchBar), findsNothing);
      expect(find.byIcon(Icons.arrow_back_ios), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing);
    });
  });
}
