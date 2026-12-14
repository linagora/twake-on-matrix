import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/app_update/datasources/forced_update_switch_datasource.dart';
import 'package:twake_chat/domain/model/app_twake_information.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_well_known_extension.dart';

/// `app.twake.chat.enable_forced_update` of the well-known of the homeserver:
/// false stops the forced update for its users, whatever the store shows.
class ForcedUpdateSwitch implements ForcedUpdateSwitchDatasource {
  const ForcedUpdateSwitch(this._client);

  static const key = 'enable_forced_update';

  /// Read at each call: the account on screen may have changed. Null when
  /// nobody is signed in.
  final Client? Function() _client;

  /// The last well-known read answers when the server does not; on when it
  /// says nothing.
  @override
  Future<bool> isOn() async {
    final wellKnown = await _client()?.getWellKnownOrFallback();
    final app = wellKnown
        ?.additionalProperties[AppTwakeInformation.appTwakeInformationKey];
    return app is! Map || app[key] != false;
  }
}
