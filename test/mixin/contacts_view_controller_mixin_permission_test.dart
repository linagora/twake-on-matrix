import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/usecase/search/search_recent_chat_interactor.dart';
import 'package:twake_chat/presentation/mixins/contacts_view_controller_mixin.dart';
import 'package:twake_chat/utils/platform_infos.dart';

class _Screen with ContactsViewControllerMixin {}

const _permissions = MethodChannel('flutter.baseflow.com/permissions/methods');

void main() {
  setUp(() => getIt.registerSingleton(SearchRecentChatInteractor()));
  tearDown(() => getIt.reset());

  testWidgets('leavingThePageWhileTheStatusLoads_asksNothing', (tester) async {
    PlatformInfos.isTestingForIOS = true;
    addTearDown(() => PlatformInfos.isTestingForIOS = false);
    // 0 is PermissionStatus.denied on the channel.
    final status = Completer<int>();
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _permissions,
      (call) {
        calls.add(call.method);
        return call.method == 'checkPermissionStatus'
            ? status.future
            : Future.value();
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        _permissions,
        null,
      ),
    );
    late BuildContext context;
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        child: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );

    final screen = _Screen();
    addTearDown(screen.disposeContactsMixin);
    final asked = screen.displayContactPermissionDialog(context);
    await tester.pumpWidget(const SizedBox());
    status.complete(0);

    await expectLater(asked, completes);
    expect(calls, ['checkPermissionStatus']);
  });
}
