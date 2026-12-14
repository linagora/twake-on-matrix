import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/share_targets_channel.dart';

import '../fake_client.dart';

/// Need (PR #4072): the icon of a chat in the share sheet is fetched from the
/// authenticated media path of the homeserver (spec v1.11), the access token
/// in the Authorization header only, never in the URL, and never sent to an
/// origin other than the homeserver.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Client client;
  final avatar = Uri.parse('mxc://example.org/abc');

  setUp(() async {
    client = await getClient();
  });

  test('the avatar is read from the authenticated media path', () async {
    final request = await ShareTargetsChannel.avatarRequest(client, avatar);

    expect(
      request?.url.path,
      startsWith('/_matrix/client/v1/media/thumbnail/'),
    );
    expect(request?.url.origin, client.homeserver?.origin);
  });

  test('the token goes in the header, never in the URL', () async {
    final request = await ShareTargetsChannel.avatarRequest(client, avatar);

    expect(request?.headers, {'authorization': 'Bearer ${client.accessToken}'});
    expect(request?.url.toString(), isNot(contains(client.accessToken!)));
  });

  test('a thumbnail served from another origin gets no token', () async {
    client.contentScannerConfig = MatrixContentScannerConfig(
      downloadUri: Uri.parse('https://scanner.other.org/download'),
      downloadThumbnailUri: Uri.parse('https://scanner.other.org/thumbnail'),
      downloadEncryptedUri: Uri.parse('https://scanner.other.org/encrypted'),
    );

    final request = await ShareTargetsChannel.avatarRequest(client, avatar);

    expect(request?.url.host, 'scanner.other.org');
    expect(request?.headers, isEmpty);
  });

  test('no avatar, or not an mxc one, gives no request', () async {
    expect(await ShareTargetsChannel.avatarRequest(client, null), isNull);
    expect(
      await ShareTargetsChannel.avatarRequest(
        client,
        Uri.parse('https://example.org/a.png'),
      ),
      isNull,
    );
  });
}
