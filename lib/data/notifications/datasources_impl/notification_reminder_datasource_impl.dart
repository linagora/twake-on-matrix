import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/data/notifications/datasources/notification_reminder_datasource.dart';

class NotificationReminderDatasourceImpl
    implements NotificationReminderDatasource {
  const NotificationReminderDatasourceImpl();

  static const _key = 'twake-chat.notification-reminder.dismissed-at';

  @override
  Future<DateTime?> readDismissedAt() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.get(_key);
    return stored is int ? DateTime.fromMillisecondsSinceEpoch(stored) : null;
  }

  @override
  Future<void> writeDismissedAt(DateTime time) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key, time.millisecondsSinceEpoch);
  }
}
