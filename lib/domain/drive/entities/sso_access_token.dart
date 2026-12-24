import 'package:freezed_annotation/freezed_annotation.dart';

part 'sso_access_token.freezed.dart';

@freezed
abstract class SsoAccessToken with _$SsoAccessToken {
  const SsoAccessToken._();

  const factory SsoAccessToken({
    required String value,
    required DateTime expiresAt,
  }) = _SsoAccessToken;

  @override
  String toString() => 'SsoAccessToken(expiresAt: $expiresAt)';
}
