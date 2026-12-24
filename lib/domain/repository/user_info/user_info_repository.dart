import 'package:twake_chat/domain/model/user_info/user_info.dart';
import 'package:twake_chat/domain/model/user_info/user_info_visibility.dart';
import 'package:twake_chat/domain/model/user_info/user_info_visibility_request.dart';

abstract class UserInfoRepository {
  Future<UserInfo> getUserInfo(String userId, {bool refresh = false});

  Future<UserInfoVisibility> getUserVisibility(String userId);

  Future<UserInfoVisibility> updateUserInfoVisibility(
    String userId,
    UserInfoVisibilityRequest userInfoVisibility,
  );
}
