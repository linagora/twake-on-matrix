import 'package:json_annotation/json_annotation.dart';

part 'oidc_access_token_model.g.dart';

@JsonSerializable(
  checked: true,
  createToJson: false,
  fieldRename: FieldRename.snake,
)
class OidcAccessTokenModel {
  const OidcAccessTokenModel({
    required this.accessToken,
    this.expiresIn = 0,
    this.refreshToken,
  });

  factory OidcAccessTokenModel.fromJson(Map<String, dynamic> json) =>
      _$OidcAccessTokenModelFromJson(json);

  final String accessToken;
  final int expiresIn;
  final String? refreshToken;
}
