import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/analytics/analytics_endpoint.dart';

void main() {
  test('reads the side service of the app.twake.chat object', () {
    expect(
      analyticsBaseUrl({
        'app.twake.chat': {
          'side_service': {'base_url': 'https://side.example.com'},
        },
      }),
      Uri.parse('https://side.example.com'),
    );
  });

  test('falls back on the former assistants.base_url', () {
    expect(
      analyticsBaseUrl({
        'app.twake.chat': {
          'assistants': {'base_url': 'https://assistants.example.com'},
        },
      }),
      Uri.parse('https://assistants.example.com'),
    );
  });

  test('the side service wins over the former name', () {
    expect(
      analyticsBaseUrl({
        'app.twake.chat': {
          'side_service': {'base_url': 'https://side.example.com'},
          'assistants': {'base_url': 'https://assistants.example.com'},
        },
      }),
      Uri.parse('https://side.example.com'),
    );
  });

  test(
    'a plain http side service is refused: the token would travel clear',
    () {
      expect(
        analyticsBaseUrl({
          'app.twake.chat': {
            'side_service': {'base_url': 'http://side.example.com'},
          },
        }),
        isNull,
      );
    },
  );

  test('a refused http side service leaves the https fallback a chance', () {
    expect(
      analyticsBaseUrl({
        'app.twake.chat': {
          'side_service': {'base_url': 'http://side.example.com'},
          'assistants': {'base_url': 'https://assistants.example.com'},
        },
      }),
      Uri.parse('https://assistants.example.com'),
    );
  });

  test('another scheme than https is refused', () {
    expect(
      analyticsBaseUrl({
        'app.twake.chat': {
          'side_service': {'base_url': 'ftp://side.example.com'},
        },
      }),
      isNull,
    );
  });

  for (final wellKnown in <String, Map<String, Object?>>{
    'no well-known': {},
    'no app.twake.chat': {
      'm.homeserver': {'base_url': 'https://matrix.example.com'},
    },
    'no base url': {'app.twake.chat': <String, Object?>{}},
    'an empty base url': {
      'app.twake.chat': {
        'side_service': {'base_url': ''},
      },
    },
    'a base url that is not a url': {
      'app.twake.chat': {
        'side_service': {'base_url': 'not a url'},
      },
    },
  }.entries) {
    test('${wellKnown.key}: analytics are off', () {
      expect(analyticsBaseUrl(wellKnown.value), isNull);
    });
  }
}
