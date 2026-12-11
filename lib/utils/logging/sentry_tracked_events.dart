enum SentryTrackedEvents {
  // ── Sample (isExample: true → ignored by SentryLogger) ───────────────────
  failedToLoadTimeline('Failed to load timeline', isExample: true),
  // ── Active tracked events ─────────────────────────────────────────────────
  pushHelperCrashed('Push Helper has crashed!'),
  pushEventFetchFailed('[Push] Unable to fetch the event of the push'),
  missingLastMessage('Missing-last-message'),
  wrongMemberCount('Wrong-member-count'),
  notificationGoToRoomFailed('[Push] Failed to open room'),
  notificationPayloadParseFailed(
    '[Push] onSelectNotification: failed to parse payload',
  ),
  notificationGetTokenFailed('[Push] cannot get token'),
  notificationGetInitialFailed('[Push] Failed to get initial notification'),
  iOSNotificationPayloadParseFailed(
    '[Push] iOSUserSelectedNoti: failed to parse payload',
  ),
  unableToReadCachedRecoveryKey('Unable to read cached recovery key'),
  unableToStoreRecoveryKey('Unable to store recovery key'),
  unableToStartSelfVerification('Unable to start self verification'),
  unableToUnlockSsss('Unable to unlock SSSS');

  const SentryTrackedEvents(this.message, {this.isExample = false});

  final String message;

  final bool isExample;

  static Iterable<SentryTrackedEvents> get active =>
      values.where((e) => !e.isExample);
}
