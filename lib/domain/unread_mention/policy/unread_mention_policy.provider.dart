import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/unread_mention/policy/unread_mention_policy.dart';

part 'unread_mention_policy.provider.g.dart';

@riverpod
UnreadMentionPolicy unreadMentionPolicy(Ref ref) => const UnreadMentionPolicy();
