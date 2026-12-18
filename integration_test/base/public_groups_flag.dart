import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:patrol/patrol.dart';
import 'package:twake_chat/domain/model/homeserver_summary.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/widgets/matrix.dart' as twake;

/// Turns the public groups flag on without `server_acl`: the test homeserver
/// serves no HTTPS well-known to carry it.
void enablePublicGroups(PatrolIntegrationTester $) {
  final context = $.tester.element(find.byType(Scaffold).first);
  final container = ProviderScope.containerOf(context);
  final summary = container.read(loginHomeserverSummaryProvider);
  final homeserver = twake.Matrix.of(context).client.homeserver;
  if (homeserver == null) throw StateError('No homeserver to enable on.');
  container
      .read(loginHomeserverSummaryProvider.notifier)
      .set(
        HomeserverSummary(
          discoveryInformation: DiscoveryInformation(
            mHomeserver: HomeserverInformation(baseUrl: homeserver),
            additionalProperties: {
              ...?summary?.discoveryInformation?.additionalProperties,
              'app.twake.chat': {
                'public_groups': {'enabled': true},
              },
            },
          ),
          versions: summary?.versions ?? GetVersionsResponse(versions: []),
          loginFlows: summary?.loginFlows ?? [],
        ),
      );
}
