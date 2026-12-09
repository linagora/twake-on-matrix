import 'package:twake_chat/pages/settings_dashboard/settings_3pid/settings_3pid.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';

import 'package:twake_chat/widgets/layouts/max_width_body.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';

class Settings3PidView extends ConsumerWidget {
  final Settings3PidController controller;

  const Settings3PidView(this.controller, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(matrixClientProvider);
    controller.request ??= client.getAccount3PIDs();
    return Scaffold(
      appBar: TwakeAppBar(
        title: L10n.of(context)!.passwordRecovery,
        actions: [
          IconButton(
            icon: const Icon(Icons.add_outlined),
            onPressed: controller.add3PidAction,
            tooltip: L10n.of(context)!.addEmail,
          ),
        ],
        context: context,
      ),
      body: MaxWidthBody(
        child: FutureBuilder<List<ThirdPartyIdentifier>?>(
          future: controller.request,
          builder:
              (
                BuildContext context,
                AsyncSnapshot<List<ThirdPartyIdentifier>?> snapshot,
              ) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      snapshot.error.toString(),
                      textAlign: TextAlign.center,
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                  );
                }
                final identifier = snapshot.data!;
                return Column(
                  children: [
                    ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Theme.of(
                          context,
                        ).scaffoldBackgroundColor,
                        foregroundColor: identifier.isEmpty
                            ? TwakeUiColors.of(context).warning.main
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                        child: Icon(
                          identifier.isEmpty
                              ? Icons.warning_outlined
                              : Icons.info_outlined,
                        ),
                      ),
                      title: Text(
                        identifier.isEmpty
                            ? L10n.of(context)!.noPasswordRecoveryDescription
                            : L10n.of(
                                context,
                              )!.withTheseAddressesRecoveryDescription,
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView.builder(
                        itemCount: identifier.length,
                        itemBuilder: (BuildContext context, int i) => ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Theme.of(
                              context,
                            ).scaffoldBackgroundColor,
                            foregroundColor: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                            child: Icon(identifier[i].iconData),
                          ),
                          title: Text(identifier[i].address),
                          trailing: IconButton(
                            tooltip: L10n.of(context)!.delete,
                            icon: const Icon(Icons.delete_forever_outlined),
                            color: Theme.of(context).colorScheme.error,
                            onPressed: () =>
                                controller.delete3Pid(identifier[i]),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
        ),
      ),
    );
  }
}

extension on ThirdPartyIdentifier {
  IconData get iconData {
    switch (medium) {
      case ThirdPartyIdentifierMedium.email:
        return Icons.mail_outline_rounded;
      case ThirdPartyIdentifierMedium.msisdn:
        return Icons.phone_android_outlined;
    }
  }
}
