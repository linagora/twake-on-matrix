import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/presentation/mixins/connect_page_mixin.dart';

void main() {
  group('ConnectPageMixin.loginRedirect', () {
    test('comes back to the app scheme on mobile and macOS', () {
      final redirect = ConnectPageMixin.loginRedirect(loopback: false);

      expect(redirect.redirectUrl, 'twake.chat://login');
      expect(redirect.callbackUrlScheme, 'twake.chat');
    });

    test('comes back to the loopback server on Windows and Linux', () {
      final redirect = ConnectPageMixin.loginRedirect(loopback: true);
      const port = ConnectPageMixin.loopbackRedirectPort;

      expect(redirect.redirectUrl, 'http://127.0.0.1:$port/login');
      // flutter_web_auth_2 binds its server to the port of this origin and
      // only takes an http URL on localhost or 127.0.0.1.
      final callback = Uri.parse(redirect.callbackUrlScheme);
      expect(callback.scheme, 'http');
      expect(callback.host, '127.0.0.1');
      expect(callback.port, port);
      expect(
        Uri.parse(redirect.redirectUrl).origin,
        redirect.callbackUrlScheme,
      );
    });
  });
}
