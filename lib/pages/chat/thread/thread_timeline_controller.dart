import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/thread/datasources_impl/thread_room_source.provider.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/domain/thread/entities/thread_replies_page.dart';
import 'package:twake_chat/domain/thread/usecases/get_thread_replies_use_case.provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_events.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';

part 'thread_timeline_controller.g.dart';

@riverpod
class ThreadTimelineController extends _$ThreadTimelineController {
  final Completer<void> _ready = Completer<void>();
  ThreadEvents? _events;
  var _opening = 0;

  Future<void> get ready => _ready.future;

  @override
  ThreadTimelineState build(ThreadRef thread) {
    final client = ref.watch(matrixClientProvider);
    final source = ref.watch(threadRoomSourceProvider(thread));
    final getReplies = ref.watch(getThreadRepliesUseCaseProvider(client));
    final counters = client.threadUnread;
    ref.onDispose(_close);
    final opening = ++_opening;

    Future<void> open() async {
      final root = await source.loadRoot();
      if (!ref.mounted || opening != _opening) return;
      final events = ThreadEvents(
        rootEventId: thread.rootEventId,
        loadedRoot: root,
        fetchPage: (from) async {
          final page = await getReplies.execute(
            roomId: thread.roomId,
            request: ThreadRepliesRequest(
              rootEventId: thread.rootEventId,
              from: from,
            ),
          );
          return (events: page.replies, nextBatch: page.nextBatch);
        },
        onPageReply: (reply) => counters?.rememberThreadReply(reply),
        onChanged: _publish,
      )..listenTo(source);
      _events = events;
      _publish();
      await events.ready;
      if (!_ready.isCompleted) _ready.complete();
    }

    unawaited(open());
    return ThreadEvents.none;
  }

  Future<void> loadMore() => _events?.loadMore() ?? Future.value();

  void _publish() {
    final events = _events;
    if (events != null) state = events.view;
  }

  void _close() {
    _events?.close();
    _events = null;
    if (!_ready.isCompleted) _ready.complete();
  }
}
