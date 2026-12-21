import 'package:dio/dio.dart';
import 'package:json_annotation/json_annotation.dart'
    show CheckedFromJsonException;
import 'package:matrix/matrix.dart' show Logs;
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
    try {
      return TaskBoardModel.fromJson(board).toEntity();
    } on CheckedFromJsonException {
      Logs().w('TasksSourceImpl::readBoard: unexpected board');
      throw const TasksRequestFailed();
    }
  }

  Future<Map<String, dynamic>> _send(String method, List<String> path) async {
    final tasksUrl = _tasksUrl;
    if (tasksUrl == null) throw const TasksRequestFailed();
    final token = await _obtainToken();
    try {
      final response = await _dio.requestUri<Object?>(
        tasksUrl.replace(pathSegments: ['api', ...path]),
        options: Options(
          method: method,
          headers: {'Authorization': 'Bearer $token'},
          followRedirects: false,
        ),
      );
      final data = response.data;
      if (data is Map<String, dynamic>) return data;
      throw const TasksRequestFailed();
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      Logs().w('TasksSourceImpl::_send: ${e.type.name}, status $status');
      if (status == 401) _forgetToken();
      throw const TasksRequestFailed();
    }
  }
}
