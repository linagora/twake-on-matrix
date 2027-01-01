import 'package:flutter_test/flutter_test.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:twake_chat/presentation/extensions/shared_media_file_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';

void main() {
  tearDown(() {
    PlatformInfos.isTestingForAndroid = false;
    PlatformInfos.isTestingForIOS = false;
  });

  SharedMediaFile shared(SharedMediaType type) =>
      SharedMediaFile(path: 'https://links.twake.app/chat', type: type);

  test('on Android a url or mailto is an opened link, not a file', () {
    PlatformInfos.isTestingForAndroid = true;

    for (final type in SharedMediaType.values) {
      expect(
        shared(type).isAndroidOpenedLink(),
        type == SharedMediaType.url || type == SharedMediaType.mailto,
        reason: type.value,
      );
    }
  });

  test('on iOS a shared url stays a share', () {
    PlatformInfos.isTestingForIOS = true;

    expect(shared(SharedMediaType.url).isAndroidOpenedLink(), isFalse);
    expect(shared(SharedMediaType.url).isIOSTextAndUrl(), isTrue);
  });
}
