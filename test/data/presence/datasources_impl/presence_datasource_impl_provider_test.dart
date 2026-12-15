import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/presence/datasources_impl/presence_datasource_impl.provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

class _FakeClient extends Fake implements Client {}

void main() {
  test('keeps one datasource while nobody watches a presence', () async {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        activeMatrixClientProvider.overrideWith((ref) => _FakeClient()),
      ],
    );
    final first = container.read(presenceDatasourceProvider);

    await container.pump();

    expect(container.read(presenceDatasourceProvider), same(first));
  });
}
