import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/model/call/call_person.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/call/providers/call_people_provider.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';

/// Before the call: the room, who is already in its call, and the way in.
class CallLobby extends ConsumerWidget {
  const CallLobby({
    required this.roomId,
    required this.title,
    required this.onJoin,
    this.avatarUrl,
    this.ring = true,
    super.key,
  });

  static const _avatarSize = 96.0;
  static const _peopleShown = 5;

  final String roomId;
  final String title;
  final Uri? avatarUrl;
  final VoidCallback onJoin;
  final bool ring;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final textStyle = LinagoraTextStyle.material();
    final people =
        ref.watch(callPeopleProvider(roomId)).value ?? const <CallPerson>[];
    final stackStyle = LinagoraStackedAvatarsStyle.dark();
    return Padding(
      padding: const EdgeInsets.all(LinagoraSpacing.base * 3),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            const Spacer(),
            Avatar(mxContent: avatarUrl, name: title, size: _avatarSize),
            const SizedBox(height: LinagoraSpacing.base * 2),
            Text(
              title,
              textAlign: TextAlign.center,
              style: textStyle.headlineSmall.copyWith(color: Colors.white),
            ),
            const SizedBox(height: LinagoraSpacing.base),
            Text(
              people.isEmpty
                  ? l10n.callStartsAudioOnly
                  : l10n.callPeopleInIt(people.length),
              textAlign: TextAlign.center,
              style: textStyle.bodyLarge.copyWith(color: Colors.white),
            ),
            if (people.isNotEmpty) ...[
              const SizedBox(height: LinagoraSpacing.base * 2),
              LinagoraStackedAvatars(
                key: const Key('call-people'),
                maxVisible: _peopleShown,
                style: stackStyle,
                semanticLabel: people
                    .map((person) => person.displayName)
                    .join(', '),
                avatars: [
                  for (final person in people)
                    Avatar(
                      mxContent: person.avatarUrl,
                      name: person.displayName,
                      size: stackStyle.size,
                    ),
                ],
              ),
            ],
            const Spacer(flex: 2),
            FilledButton(
              key: Key(people.isEmpty ? 'call-start' : 'call-join'),
              onPressed: onJoin,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0A84FF),
                foregroundColor: Colors.white,
              ),
              child: Text(
                people.isNotEmpty
                    ? l10n.callJoinPeople(people.length)
                    : ring
                    ? l10n.startCall
                    : l10n.startCallWithoutRinging,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
