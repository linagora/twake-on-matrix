import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/model/thread/thread_prefs.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/domain/model/thread/thread_unread.dart';
import 'package:twake_chat/utils/thread_unread/thread_prefs_local_writes.dart';

abstract interface class ThreadUnreadAccess implements Listenable {
  ThreadPrefsLocalWrites get localWrites;

  Listenable get resolvedChanges;

  Iterable<ThreadRef> get followedThreads;

  ThreadFollow followOf(ThreadRef thread);

  ThreadPref? prefOf(ThreadRef thread);

  Event? latestReplyOf(ThreadRef thread);

  Set<String> knownThreadReplyIds(Room room);

  int unreadCount(ThreadRef thread);

  List<ThreadUnread> threadsOf(Room room);

  Future<bool?> followOnceKnown(ThreadRef thread);

  Future<Event?> threadRoot(ThreadRef thread, {bool serverFirst = false});

  void rememberThreadReply(Event reply);
}
