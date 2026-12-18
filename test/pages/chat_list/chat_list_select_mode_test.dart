import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:twake_chat/pages/chat_list/chat_list.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));
  tearDown(() => GetIt.instance.reset());

  test('a bulk action leaves select mode before the server answers', () async {
    final controller = ChatListController()..toggleSelectMode();
    final answer = Completer<void>();

    final done = controller.actionWithToggleSelectMode(() => answer.future);

    expect(controller.isSelectMode, isFalse);
    answer.complete();
    await done;
    expect(controller.isSelectMode, isFalse);
  });
}
