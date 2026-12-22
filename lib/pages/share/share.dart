import 'package:twake_chat/pages/share/share_view.dart';
import 'package:twake_chat/presentation/extensions/client_extension.dart';
import 'package:twake_chat/presentation/mixins/search_recent_chat_mixin.dart';
import 'package:twake_chat/presentation/mixins/send_files_mixin.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/extension/value_notifier_extension.dart';
import 'package:twake_chat/utils/share_to_target.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matrix/matrix.dart';
import 'package:scroll_to_index/scroll_to_index.dart';

class Share extends ConsumerStatefulWidget {
  const Share({super.key});

  @override
  ConsumerState<Share> createState() => ShareController();
}

class ShareController extends ConsumerState<Share>
    with SendFilesMixin, SearchRecentChat {
  final isSearchModeNotifier = ValueNotifier(false);

  final AutoScrollController recentChatScrollController =
      AutoScrollController();

  final searchFocusNode = FocusNode();

  final selectedChatNotifier = ValueNotifier<String>('');

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addPostFrameCallback((_) async {
      listenToSearch(
        context: context,
        filteredRoomsForAll: filteredRoomsForAll,
      );
      recentlyChatsNotifier.value = filteredRoomsForAll;
    });
  }

  @override
  void dispose() {
    isSearchModeNotifier.dispose();
    recentChatScrollController.dispose();
    searchFocusNode.dispose();
    selectedChatNotifier.dispose();
    disposeSearchRecentChat();
    super.dispose();
  }

  void onToggleSelectChat(String id) {
    selectedChatNotifier.value = id;
  }

  void toggleSearchMode() {
    isSearchModeNotifier.toggle();
  }

  void closeSearchBar() {
    searchTextEditingController.clear();
    searchFocusNode.unfocus();
    isSearchModeNotifier.value = false;
  }

  void shareTo(String roomId) async {
    final room = Room(
      id: selectedChatNotifier.value,
      client: ref.read(matrixClientProvider),
    );
    final matrix = Matrix.of(context);
    final share = PendingShare(
      content: matrix.shareContent,
      files: matrix.shareContentList,
    );
    final isText = share.files.isEmpty && share.content != null;
    if (isText) Navigator.pop(context);
    final route = shareToRoom(room, share);
    if (route == null) return;
    matrix.clearShareContentList();
    if (isText) {
      route.go(context);
    } else {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) route.go(context);
      });
    }
  }

  List<Room> get filteredRoomsForAll =>
      ref.read(matrixClientProvider).acceptedRooms;

  @override
  Widget build(BuildContext context) {
    return ShareView(this);
  }
}
