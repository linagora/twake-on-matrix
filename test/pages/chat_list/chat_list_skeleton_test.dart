import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_list/chat_list_item_style.dart';
import 'package:twake_chat/pages/chat_list/chat_list_skeleton.dart';
import 'package:twake_chat/widgets/avatar/avatar_style.dart';

Future<void> _pump(WidgetTester tester) {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  return tester.pumpWidget(
    const MaterialApp(
      locale: Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(body: ChatListSkeleton()),
    ),
  );
}

void main() {
  testWidgets('draws chat rows at the real row height and avatar size', (
    tester,
  ) async {
    await _pump(tester);

    final bones = find.byWidgetPredicate((widget) => widget is Bone);
    final avatars = [
      for (var i = 0; i < bones.evaluate().length; i++)
        tester.getRect(bones.at(i)),
    ].where((rect) => rect.size == const Size.square(AvatarStyle.defaultSize));
    expect(avatars.length, greaterThan(1));
    expect(
      avatars.elementAt(1).top - avatars.first.top,
      ChatListItemStyle.chatItemHeight,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('reads as loading to screen readers', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    expect(find.bySemanticsLabel('Loading...'), findsOneWidget);
    handle.dispose();
  });
}
