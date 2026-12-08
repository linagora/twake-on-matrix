import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/assistant/models/side_service_url.dart';

void main() {
  Uri? urlOf(Object? app) => sideServiceUrlOf({'app.twake.chat': app});

  Map<String, Object?> service(Object? url) => {'base_url': url};

  test('reads side_service', () {
    expect(
      urlOf({'side_service': service('https://side.example.com/api')}),
      Uri.parse('https://side.example.com/api'),
    );
  });

  test('falls back to the former assistants key', () {
    expect(
      urlOf({'assistants': service('https://old.example.com')}),
      Uri.parse('https://old.example.com'),
    );
  });

  test('prefers side_service over the former key', () {
    expect(
      urlOf({
        'side_service': service('https://new.example.com'),
        'assistants': service('https://old.example.com'),
      })?.host,
      'new.example.com',
    );
  });

  test('refuses what would send the token in clear or nowhere', () {
    for (final url in [
      'http://side.example.com',
      'https:///path',
      'side',
      '',
      42,
      null,
    ]) {
      expect(urlOf({'side_service': service(url)}), isNull, reason: '$url');
    }
  });

  test('is null without the service', () {
    expect(sideServiceUrlOf(null), isNull);
    expect(sideServiceUrlOf(const {}), isNull);
    expect(urlOf('text'), isNull);
    expect(urlOf({'side_service': 'https://side.example.com'}), isNull);
  });
}
