import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/pages/chat/events/message/message_pull_down_menu.dart';

void main() {
  testWidgets('a destructive item is in the error colour, any other in the '
      'neutral one', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (built) {
            context = built;
            return const SizedBox();
          },
        ),
      ),
    );

    Color? colourOf({required bool isDestructive}) =>
        MessagePullDownMenu.itemTheme(
          context,
          isDestructive: isDestructive,
        ).textStyle?.color;

    expect(colourOf(isDestructive: true), LinagoraSysColors.material().error);
    expect(
      colourOf(isDestructive: false),
      LinagoraRefColors.material().neutral[30],
    );
  });
}
