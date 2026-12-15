import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/repository/tom_configurations_repository_impl.provider.dart';
import 'package:twake_chat/domain/exception/tom_configuration_not_found.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';

part 'sso_logout_url_provider.g.dart';

/// The SSO sign-out link of the active account, or null when it did not log
/// in with a token or has no ToM configuration.
@riverpod
Future<String?> ssoLogoutUrl(Ref ref) async {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) return null;
  final repository = ref.watch(tomConfigurationsRepositoryProvider);
  try {
    final configurations = await repository.getTomConfigurations(userId);
    final authUrl = configurations.authUrl;
    if (configurations.loginType != LoginType.mLoginToken || authUrl == null) {
      return null;
    }
    return '$authUrl?logout=1';
  } on ToMConfigurationNotFound {
    return null;
  }
}
