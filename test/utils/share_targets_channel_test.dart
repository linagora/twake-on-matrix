import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/share_targets.dart';
import 'package:twake_chat/utils/share_targets_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('twake.chat/share_targets');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late Object? Function(MethodCall) answer;

  ShareTarget target(String room, {String name = 'Team', Uri? avatar}) =>
      ShareTarget(
        roomId: room,
        userId: '@a:example.org',
        name: name,
        avatarUrl: avatar,
      );

  List<String> methods() => calls.map((c) => c.method).toList();

  List<String> publishedIds(MethodCall call) => [
    for (final t in call.arguments as List) (t as Map)['id'] as String,
  ];

  setUp(() {
    calls = [];
    answer = (_) => true;
    PlatformInfos.isTestingForAndroid = true;
    ShareTargetsChannel.resetForTest();
    ShareTargetsChannel.avatarPathOf = (_, _) async => null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return answer(call);
    });
  });

  tearDown(() {
    PlatformInfos.isTestingForAndroid = false;
    ShareTargetsChannel.resetForTest();
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('the same targets are published once', () async {
    await ShareTargetsChannel.publish([target('!a:x')], []);
    await ShareTargetsChannel.publish([target('!a:x')], []);

    expect(methods(), ['publish']);
  });

  test(
    'the targets published before a rejected publication are sent again',
    () async {
      await ShareTargetsChannel.publish([target('!a:x')], []);
      answer = (_) => false;
      await ShareTargetsChannel.publish([target('!b:x')], []);
      answer = (_) => true;
      await ShareTargetsChannel.publish([target('!a:x')], []);

      expect(methods(), ['publish', 'publish', 'publish']);
    },
  );

  test('a room whose avatar alone changed is published again', () async {
    await ShareTargetsChannel.publish([
      target('!a:x', avatar: Uri.parse('mxc://x/old')),
    ], []);
    await ShareTargetsChannel.publish([
      target('!a:x', avatar: Uri.parse('mxc://x/new')),
    ], []);

    expect(methods(), ['publish', 'publish']);
  });

  test('a publication the platform rejects (false) is retried at the next '
      'publish', () async {
    answer = (_) => false;
    await ShareTargetsChannel.publish([target('!a:x')], []);
    answer = (_) => true;
    await ShareTargetsChannel.publish([target('!a:x')], []);

    expect(methods(), ['publish', 'publish']);
  });

  test('a publication that throws is retried at the next publish', () async {
    answer = (_) => throw PlatformException(code: 'rate_limited');
    await ShareTargetsChannel.publish([target('!a:x')], []);
    answer = (_) => true;
    await ShareTargetsChannel.publish([target('!a:x')], []);

    expect(methods(), ['publish', 'publish']);
  });

  test('a clear() issued while an older publish downloads avatars wins: '
      'the old publish sends nothing and is not remembered', () async {
    final download = Completer<String?>();
    ShareTargetsChannel.avatarPathOf = (_, _) => download.future;
    final older = ShareTargetsChannel.publish([target('!a:x')], []);

    await ShareTargetsChannel.clear();
    download.complete('/cache/a.png');
    await older;

    expect(methods(), ['clear']);

    ShareTargetsChannel.avatarPathOf = (_, _) async => null;
    await ShareTargetsChannel.publish([target('!a:x')], []);
    expect(methods(), ['clear', 'publish']);
  });

  test('a newer publish issued while an older one downloads avatars wins: '
      'the old one sends nothing and is not remembered', () async {
    final download = Completer<String?>();
    ShareTargetsChannel.avatarPathOf = (t, _) =>
        t.roomId == '!old:x' ? download.future : Future.value(null);
    final older = ShareTargetsChannel.publish([target('!old:x')], []);

    await ShareTargetsChannel.publish([target('!new:x')], []);
    download.complete('/cache/old.png');
    await older;

    expect(methods(), ['publish']);
    expect(publishedIds(calls.single), ['!new:x @a:example.org']);

    await ShareTargetsChannel.publish([target('!old:x')], []);
    expect(methods(), ['publish', 'publish']);
  });

  test('a logout clear issued while a publish redoes a failed clear wins: '
      'the publish sends nothing', () async {
    answer = (_) => throw PlatformException(code: 'boom');
    await ShareTargetsChannel.clear();
    final retry = Completer<void>();
    answer = (call) =>
        call.method == 'clear' && calls.length == 2 ? retry.future : true;
    final older = ShareTargetsChannel.publish([target('!a:x')], []);
    await pumpEventQueue();

    await ShareTargetsChannel.clear();
    retry.complete();
    await older;

    expect(methods(), ['clear', 'clear', 'clear']);
  });

  test('a publish that redoes a failed clear then publishes', () async {
    answer = (_) => throw PlatformException(code: 'boom');
    await ShareTargetsChannel.clear();
    answer = (_) => true;

    await ShareTargetsChannel.publish([target('!a:x')], []);

    expect(methods(), ['clear', 'clear', 'publish']);
  });

  group('clear', () {
    for (final ios in [false, true]) {
      test('${ios ? 'iOS' : 'Android'} asks the platform to clear', () async {
        PlatformInfos.isTestingForAndroid = !ios;
        PlatformInfos.isTestingForIOS = ios;
        addTearDown(() => PlatformInfos.isTestingForIOS = false);

        await ShareTargetsChannel.clear();

        expect(methods(), ['clear']);
      });
    }
  });

  group('remove (the chats the user left, iOS)', () {
    setUp(() {
      PlatformInfos.isTestingForAndroid = false;
      PlatformInfos.isTestingForIOS = true;
    });

    tearDown(() => PlatformInfos.isTestingForIOS = false);

    test('hands the ids to the platform', () async {
      await ShareTargetsChannel.remove(['!a:x @a:example.org']);

      expect(methods(), ['remove']);
      expect(calls.single.arguments, ['!a:x @a:example.org']);
    });

    test('with nothing left, calls nothing', () async {
      await ShareTargetsChannel.remove([]);

      expect(calls, isEmpty);
    });

    test('a platform that throws is survived', () async {
      answer = (_) => throw PlatformException(code: 'boom');

      await ShareTargetsChannel.remove(['!a:x @a:example.org']);

      expect(methods(), ['remove']);
    });

    test('ids that failed are sent again with the next removal', () async {
      answer = (_) => throw PlatformException(code: 'boom');
      await ShareTargetsChannel.remove(['!a:x @a:example.org']);
      answer = (_) => null;

      await ShareTargetsChannel.remove([]);
      await ShareTargetsChannel.remove([]);

      expect(methods(), ['remove', 'remove']);
      expect(calls.last.arguments, ['!a:x @a:example.org']);
    });

    test('a clear that failed is done again at the next publish', () async {
      answer = (_) => throw PlatformException(code: 'boom');
      await ShareTargetsChannel.clear();
      answer = (_) => null;

      await ShareTargetsChannel.publish([target('!a:x')], []);
      await ShareTargetsChannel.publish([target('!a:x')], []);

      expect(methods(), ['clear', 'clear']);
    });

    test(
      'publish does nothing: iOS offers the donations of the notifications',
      () async {
        await ShareTargetsChannel.publish([target('!a:x')], []);

        expect(calls, isEmpty);
      },
    );
  });

  group('remove on Android', () {
    test('calls nothing: the next publish drops the chats', () async {
      await ShareTargetsChannel.remove(['!a:x @a:example.org']);

      expect(calls, isEmpty);
    });
  });
}
