import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/datasource_impl/device_settings/devices_datasource_impl.dart';

class _UiaClient extends Fake implements Client {
  _UiaClient(this.uiaAuth);

  final AuthenticationData uiaAuth;
  final deletedDevices = <List<String>>[];
  final deleteAuths = <AuthenticationData?>[];

  @override
  Future<T> uiaRequestBackground<T>(
    Future<T> Function(AuthenticationData? auth) request,
  ) => request(uiaAuth);

  @override
  Future<void> deleteDevices(
    List<String> devices, {
    AuthenticationData? auth,
  }) async {
    deletedDevices.add(devices);
    deleteAuths.add(auth);
  }
}

void main() {
  test('deleteDevices_sendsTheInteractiveAuthWithTheRequest', () async {
    // Arrange
    final auth = AuthenticationData(type: 'm.login.password', session: 's1');
    final client = _UiaClient(auth);

    // Act
    await DevicesDatasourceImpl(client).deleteDevices(['A', 'B']);

    // Assert
    expect(client.deletedDevices, [
      ['A', 'B'],
    ]);
    expect(client.deleteAuths, [same(auth)]);
  });
}
