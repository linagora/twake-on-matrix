// ignore_for_file: invalid_annotation_target

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/model/common_settings_information.dart';
import 'package:twake_chat/domain/model/public_groups_information.dart';

part 'app_twake_information.freezed.dart';
part 'app_twake_information.g.dart';

@freezed
abstract class AppTwakeInformation with _$AppTwakeInformation {
  static const String appTwakeInformationKey = 'app.twake.chat';

  static const String supportContactKey = 'support_contact';

  const factory AppTwakeInformation({
    @JsonKey(name: 'common_settings')
    CommonSettingsInformation? commonSettingsInformation,
    @JsonKey(name: 'enable_invitations') bool? isInvitationEnabled,
    @JsonKey(name: 'enable_twake_drive') bool? isTwakeDriveEnabled,
    @JsonKey(name: 'twake_tasks_url') String? twakeTasksUrl,
    @JsonKey(name: 'public_groups')
    PublicGroupsInformation? publicGroupsInformation,
  }) = _AppTwakeInformation;

  factory AppTwakeInformation.fromJson(Map<String, dynamic> json) =>
      _$AppTwakeInformationFromJson(json);
}
