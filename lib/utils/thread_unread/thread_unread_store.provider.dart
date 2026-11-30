import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_access.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';

part 'thread_unread_store.provider.g.dart';

// TODO: [transitional] #3599 Room extensions, chat list subtitle, push helper, local notifications and icon badge still read client.threadUnread
@riverpod
ThreadUnreadAccess? threadUnreadStore(Ref ref, Client? client) =>
    client?.threadUnread;
