import 'dart:io' show HttpException, HttpStatus;

import 'package:dio/dio.dart';
import 'package:json_annotation/json_annotation.dart'
    show CheckedFromJsonException;
import 'package:matrix/matrix.dart' show Logs;
import 'package:twake_chat/domain/tasks/entities/task_destination.dart';
import 'package:twake_chat/domain/tasks/entities/created_task.dart';
import 'package:twake_chat/data/tasks/models/task_destination_model.dart';
import 'package:twake_chat/data/tasks/models/created_task_model.dart';
import 'package:twake_chat/data/tasks/models/task_board_model.dart';
import 'package:twake_chat/domain/tasks/entities/task_board.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';
import 'package:twake_chat/domain/tasks/sources/tasks_source.dart';

class TasksSourceImpl implements TasksSource {
  const TasksSourceImpl({
    required Dio dio,
    required Uri? tasksUrl,
    required Future<String> Function() obtainToken,
    required void Function() forgetToken,
  }) : _dio = dio,
       _tasksUrl = tasksUrl,
       _obtainToken = obtainToken,
       _forgetToken = forgetToken;

  final Dio _dio;
  final Uri? _tasksUrl;
  final Future<String> Function() _obtainToken;
  final void Function() _forgetToken;

  @override
  Future<TaskBoard> readBoard(String boardId) async {
    final board = await _send('GET', ['boards', boardId]);
    return _read(board, TaskBoardModel.fromJson).toEntity();
  }

  @override
  Future<List<TaskDestination>> listDestinations() async {
    final boards = await _send('GET', ['boards']);
    return [
      for (final board in _read(boards, TaskDestinationsModel.fromJson).boards)
        board.toEntity(),
    ];
  }

  @override
  Future<CreatedTask> createTask({
    required String boardId,
    required String title,
    String? sectionId,
  }) async {
    final answer = await _send(
      'POST',
      ['boards', boardId, 'tasks'],
      body: {'title': title, 'sectionId': sectionId},
      lostAnswer: const TaskMayExist(),
    );
    final task = _read(
      answer,
      CreatedTaskModel.fromJson,
      unreadable: const TaskMayExist(),
    );
    return CreatedTask(
      id: task.id,
      boardId: boardId,
      title: task.title,
      url: _origin.replace(
        pathSegments: ['boards', boardId],
        queryParameters: {'task': task.key},
      ),
    );
  }

  @override
  Future<void> describeTask(CreatedTask task, String markdown) => _send(
    'PUT',
    ['boards', task.boardId, 'tasks', task.id, 'description'],
    body: {'markdown': markdown, 'version': _firstVersion},
  );

  static const _firstVersion = 0;

  Uri get _origin => _tasksUrl ?? (throw const TasksRequestFailed());

  T _read<T>(
    Object? answer,
    T Function(Map<String, dynamic> json) parse, {
    TasksException unreadable = const TasksRequestFailed(),
  }) {
    try {
      if (answer is Map<String, dynamic>) return parse(answer);
    } on CheckedFromJsonException {
      Logs().w('TasksSourceImpl::_read: unexpected $T');
    }
    throw unreadable;
  }

  Future<Object?> _send(
    String method,
    List<String> path, {
    Map<String, Object?>? body,
    TasksException lostAnswer = const TasksRequestFailed(),
  }) async {
    final url = _origin.replace(pathSegments: ['api', ...path]);
    final token = await _obtainToken();
    try {
      final response = await _dio.requestUri<Object?>(
        url,
        data: body,
        options: Options(
          method: method,
          headers: {'Authorization': 'Bearer $token'},
          followRedirects: false,
        ),
      );
      return response.data;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      Logs().w('TasksSourceImpl::_send: ${e.type.name}, status $status');
      if (status == 401) _forgetToken();
      if (status == 403 || status == 404) throw const TasksAccessDenied();
      throw _mayHaveArrived(e) ? lostAnswer : const TasksRequestFailed();
    }
  }

  bool _mayHaveArrived(DioException e) => switch (e.type) {
    DioExceptionType.receiveTimeout ||
    DioExceptionType.transformTimeout ||
    DioExceptionType.unknown => true,
    DioExceptionType.badResponse =>
      e.response?.statusCode == HttpStatus.gatewayTimeout,
    DioExceptionType.connectionError => e.error is HttpException,
    DioExceptionType.connectionTimeout ||
    DioExceptionType.sendTimeout ||
    DioExceptionType.badCertificate ||
    DioExceptionType.cancel => false,
  };
}
