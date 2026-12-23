import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/data/tasks/datasources_impl/tasks_source.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/tasks/entities/task_board.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message_content.dart';
import 'package:twake_chat/pages/chat/events/message_download_content.dart';
import 'package:twake_chat/pages/chat/events/message_upload_content.dart';
import 'package:twake_chat/presentation/model/chat/downloading_state_presentation_model.dart';
import 'package:twake_chat/providers/tasks_url_provider.dart';
import 'package:twake_chat/utils/manager/download_manager/download_manager.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/file_widget/download_file_tile_widget.dart';
import 'package:twake_chat/widgets/file_widget/downloading_file_tile_widget.dart';
import 'package:twake_chat/widgets/file_widget/file_tile_widget.dart';
import 'package:twake_chat/widgets/mixins/download_file_on_mobile_mixin.dart';

import '../../../domain/tasks/fake_tasks_source.dart';
import '../../../fake_client.dart';
import '../../../providers/fake_active_user_id.dart';

class _FakeDownloadManager implements DownloadManager {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeUploadManager implements UploadManager {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  late Room room;

  setUp(() {
    getIt.registerSingleton(ResponsiveUtils());
    getIt.registerSingleton<DownloadManager>(_FakeDownloadManager());
    getIt.registerSingleton<UploadManager>(_FakeUploadManager());
    room = Room(
      id: '!r:example.org',
      client: Client('file-caption-task-card', database: MockDatabase()),
    );
  });

  tearDown(getIt.reset);

  Future<void> pump(
    WidgetTester tester, {
    required bool selecting,
    EventStatus status = EventStatus.synced,
    DownloadPresentationState? download,
  }) async {
    final event = Event(
      content: {
        'msgtype': MessageTypes.File,
        'body': 'See https://tasks.example.com/boards/b1?task=DEMO-1',
        'filename': 'notes.pdf',
        'info': {'mimetype': 'application/pdf', 'size': 12},
      },
      type: EventTypes.Message,
      eventId: r'$file',
      senderId: '@bob:example.org',
      originServerTs: DateTime(2026, 12, 23),
      room: room,
      status: status,
    );
    final tasks = FakeTasksSource()
      ..board = const TaskBoard(
        id: 'b1',
        sections: [],
        tasksByKey: {
          'DEMO-1': TaskSummary(
            key: 'DEMO-1',
            title: 'Write the notes',
            isDone: false,
            assignees: [],
          ),
        },
      );
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          followFakeActiveUserId(),
          tasksSourceProvider.overrideWithValue(tasks),
          tasksUrlProvider.overrideWithValue(
            Uri.parse('https://tasks.example.com'),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: MessageContent(
                event,
                videoCallBaseUrl: null,
                textColor: Colors.black,
                endOfBubbleWidget: const SizedBox.shrink(),
                ownMessage: false,
                onTapPreview: selecting ? null : () {},
                onTapSelectMode: () {},
                timeline: Timeline(
                  room: room,
                  chunk: TimelineChunk(events: [event]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (download != null) {
      tester
              .state<DownloadFileOnMobileMixin>(
                find.byType(MessageDownloadContent),
              )
              .downloadFileStateNotifier
              .value =
          download;
    }
    await tester.pump();
    await tester.pump();
  }

  void expectCard({required bool canOpen}) {
    expect(find.text('Open task'), findsOneWidget);
    expect(
      find.text('Open task').hitTestable(),
      canOpen ? findsOneWidget : findsNothing,
    );
  }

  for (final selecting in [false, true]) {
    final rule = selecting ? 'cannot be opened' : 'can be opened';
    group('while selecting: $selecting, the task of a caption $rule', () {
      testWidgets('on a file to download', (tester) async {
        await pump(tester, selecting: selecting);

        expect(find.byType(DownloadingFileTileWidget), findsOneWidget);
        expectCard(canOpen: !selecting);
      });

      testWidgets('on a file being downloaded', (tester) async {
        await pump(
          tester,
          selecting: selecting,
          download: const DownloadingPresentationState(receive: 1, total: 2),
        );

        expect(find.byType(DownloadFileTileWidget), findsOneWidget);
        expectCard(canOpen: !selecting);
      });

      testWidgets('on a downloaded file', (tester) async {
        await pump(
          tester,
          selecting: selecting,
          download: const DownloadedPresentationState(filePath: '/notes.pdf'),
        );

        expect(find.byType(FileTileWidget), findsOneWidget);
        expectCard(canOpen: !selecting);
      });

      testWidgets('on a file that failed to go out', (tester) async {
        await pump(tester, selecting: selecting, status: EventStatus.error);

        expect(find.byType(MessageUploadingContent), findsOneWidget);
        expectCard(canOpen: !selecting);
      });
    });
  }
}
