import 'package:twake_chat/domain/model/activity/activity_item.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

enum ActivityFilter {
  all,
  unread,
  mentions,
  replies,
  saved;

  bool includes(ActivityKind kind) => switch (this) {
    all => kind != ActivityKind.saved,
    unread => kind == ActivityKind.unreadRoom,
    mentions => kind == ActivityKind.mention,
    replies => kind == ActivityKind.reply,
    saved => kind == ActivityKind.saved,
  };

  String label(L10n l10n) => switch (this) {
    all => l10n.all,
    unread => l10n.activityUnread,
    mentions => l10n.activityMentions,
    replies => l10n.activityReplies,
    saved => l10n.activitySaved,
  };
}
