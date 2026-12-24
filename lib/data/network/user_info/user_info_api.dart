import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:twake_chat/data/network/dio_cache_option.dart';
import 'package:twake_chat/data/network/dio_client.dart';
import 'package:twake_chat/data/network/interceptor/matrix_dio_cache_interceptor.dart';
import 'package:twake_chat/data/network/tom_endpoint.dart';
import 'package:twake_chat/domain/model/user_info/user_info.dart';
import 'package:twake_chat/domain/model/user_info/user_info_visibility.dart';
import 'package:twake_chat/domain/model/user_info/user_info_visibility_request.dart';

class UserInfoApi {
  const UserInfoApi(this._client, this._memCacheInterceptor);

  final DioClient _client;
  final MatrixDioCacheInterceptor _memCacheInterceptor;

  Future<UserInfo> getUserInfo(String userId, {bool refresh = false}) async {
    final uri = TomEndpoint.userInfoServicePath.generateTomUserInfoEndpoint(
      userId,
    );
    _memCacheInterceptor.addUriSupportsCache([uri]);
    final response = await _client.get(
      uri,
      options: _cacheOptions(refresh: refresh).toOptions(),
    );
    return UserInfo.fromJson(response);
  }

  CacheOptions _cacheOptions({required bool refresh}) {
    final options = DioCacheOption.instance.getMemCacheOptions().copyWith(
      keyBuilder: _accountCacheKey,
    );
    if (!refresh) return options;
    return options.copyWith(
      policy: CachePolicy.refreshForceCache,
      hitCacheOnErrorExcept: const Nullable(null),
    );
  }

  static String _accountCacheKey(RequestOptions request) {
    final authorization = request.headers[HttpHeaders.authorizationHeader];
    return '${request.uri}${sha256.convert(utf8.encode('$authorization'))}';
  }

  Future<UserInfoVisibility> getUserVisibility(String userId) async {
    final uri = TomEndpoint.userInfoServicePath.userInfoVisibilityServicePath(
      userId,
    );
    final response = await _client.get(uri);
    return UserInfoVisibility.fromJson(response);
  }

  Future<UserInfoVisibility> updateUserVisibility({
    required String userId,
    required UserInfoVisibilityRequest body,
  }) async {
    final uri = TomEndpoint.userInfoServicePath.userInfoVisibilityServicePath(
      userId,
    );
    final response = await _client.postToGetBody(uri, data: body.toJson());
    return UserInfoVisibility.fromJson(response);
  }
}
