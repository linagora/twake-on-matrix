import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/domain/analytics/analytics_device_store.dart';
import 'package:twake_chat/utils/famedlysdk_store.dart';

class AnalyticsDeviceStoreImpl implements AnalyticsDeviceStore {
  AnalyticsDeviceStoreImpl(this._store, {this.userId});

  final Store _store;

  final String? userId;

  @override
  Future<AnalyticsVisit?> readVisit() async {
    final raw = await _store.getItem(SettingKeys.analyticsVisit);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      final id = json['id'];
      final lastAt = DateTime.tryParse('${json['lastAt']}');
      return id is String && lastAt != null && json['userId'] == userId
          ? AnalyticsVisit(id: id, lastAt: lastAt)
          : null;
    } on Object {
      return null;
    }
  }

  @override
  Future<void> writeVisit(AnalyticsVisit visit) => _store.setItem(
    SettingKeys.analyticsVisit,
    jsonEncode({
      'id': visit.id,
      'userId': ?userId,
      'lastAt': visit.lastAt.toUtc().toIso8601String(),
    }),
  );

  @override
  Future<void> forgetVisit() => _store.deleteItem(SettingKeys.analyticsVisit);

  @override
  Future<String?> readSnapshotWeek() =>
      _store.getItem(SettingKeys.analyticsSnapshotWeek);

  @override
  Future<void> writeSnapshotWeek(String week) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(SettingKeys.analyticsSnapshotWeek, week)) {
      await prefs.reload();
      throw Exception('The snapshot week was not kept by the disk');
    }
  }
}
