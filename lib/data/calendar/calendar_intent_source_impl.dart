import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:matrix/matrix.dart' show Logs;
import 'package:twake_chat/data/calendar/calendar_intent_source.dart';
import 'package:twake_chat/data/drive/sources/workplace_token_exchange.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_drive_picker/core.dart';

/// Opens a Calendar `CREATE io.cozy.calendar.events` intent on the workplace,
/// with the same token exchange as the Drive picker.
///
/// Logs say which step failed, the status, the service host and the client;
/// never a token, the full service link or an attendee.
class CalendarIntentSourceImpl implements CalendarIntentSource {
  CalendarIntentSourceImpl({required WorkplaceTokenExchange exchange})
    : _exchange = exchange;

  final WorkplaceTokenExchange _exchange;

  @override
  Future<CalendarIntent> createEventIntent({
    required DriveSession session,
    required Future<DriveSession> Function() renewSession,
    required List<String> attendees,
  }) async {
    try {
      final intent = await _exchange.run(
        session: session,
        renewSession: renewSession,
        callOf: (executor, _) => _CreateCalendarEventIntentCall(
          executor: executor,
          platformUrl: session.platformUrl,
          attendees: attendees,
        ),
      );
      Logs().i(
        'CalendarIntentSourceImpl::createEventIntent: intent created, '
        'service host ${intent.href.host}, client ${intent.client}',
      );
      return intent;
    } on CalendarIntentFailure {
      rethrow;
    } on DioException catch (e) {
      Logs().w(
        'CalendarIntentSourceImpl::createEventIntent: request failed, '
        '${e.type.name}, status ${e.response?.statusCode}',
      );
      throw switch (e.response?.statusCode) {
        401 || 403 => const CalendarWorkplaceUnavailable(),
        // Assumed: the stack answers 404 when no app serves the intent.
        404 => const CalendarServiceMissing(),
        _ => const CalendarIntentFailed(),
      };
    } on WorkplaceExchangeTokenException {
      Logs().e('CalendarIntentSourceImpl::createEventIntent: exchange failed');
      throw const CalendarWorkplaceUnavailable();
    } on DriveException catch (e) {
      Logs().e(
        'CalendarIntentSourceImpl::createEventIntent: session renewal failed, '
        '${e.runtimeType}',
      );
      throw const CalendarWorkplaceUnavailable();
    } on FormatException catch (e) {
      Logs().e(
        'CalendarIntentSourceImpl::createEventIntent: unreadable answer, '
        '${e.message}',
      );
      throw const CalendarIntentFailed();
    } on StateError catch (e) {
      Logs().e('CalendarIntentSourceImpl::createEventIntent: ${e.message}');
      throw const CalendarIntentFailed();
    }
  }
}

/// cozy-stack `POST /intents` for a new Calendar event.
class _CreateCalendarEventIntentCall extends WorkplaceCall<CalendarIntent> {
  const _CreateCalendarEventIntentCall({
    required this.executor,
    required this.platformUrl,
    required this.attendees,
  });

  final WorkplaceRequestExecutor executor;
  final Uri platformUrl;
  final List<String> attendees;

  @override
  BridgePolicy get bridgePolicy => BridgePolicy.bearerReplay;

  @override
  Future<CalendarIntent> call(WorkplaceAccessMode accessMode) async {
    final data = await executor.send(
      context: WorkplaceRequestContext(
        platformUrl: platformUrl,
        accessMode: accessMode,
      ),
      route: const WorkplaceRequestRoute(
        method: 'POST',
        pathSegments: ['intents'],
      ),
      body: WorkplaceRequestBody(data: _body()),
    );
    return const _CalendarIntentResponseParser().parse(data);
  }

  Map<String, Object?> _body() => {
    'data': {
      'type': 'io.cozy.intents',
      'attributes': {
        'action': 'CREATE',
        'type': 'io.cozy.calendar.events',
        'data': {'attendees': attendees},
        'permissions': ['GET'],
      },
    },
  };
}

/// Reads `data.id`, `data.attributes.client` and
/// `data.attributes.services[0].href`, refusing anything else.
class _CalendarIntentResponseParser {
  const _CalendarIntentResponseParser();

  CalendarIntent parse(Object? raw) {
    final json = raw is String ? jsonDecode(raw) : raw;
    final data = _map(_map(json)['data']);
    final id = data['id'];
    final attributes = _map(data['attributes']);
    final client = attributes['client'];
    if (id is! String || id.isEmpty || client is! String) {
      throw const FormatException('intent id or client missing');
    }
    final services = attributes['services'];
    if (services is! List || services.isEmpty) {
      Logs().w('CalendarIntentSourceImpl: the intent has no service');
      throw const CalendarServiceMissing();
    }
    final href = _map(services.first)['href'];
    final url = href is String ? Uri.tryParse(href) : null;
    if (url == null || url.scheme != 'https' || url.host.isEmpty) {
      throw const FormatException('service href missing or not https');
    }
    return CalendarIntent(intentId: id, href: url, client: client);
  }

  Map<String, dynamic> _map(Object? value) {
    if (value is Map<String, dynamic>) return value;
    throw const FormatException('expected a JSON object');
  }
}
