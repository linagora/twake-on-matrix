# Riverpod migration status

Plan: [docs/migration/04_plan_v2.md](docs/migration/04_plan_v2.md) ·
Rules: [ADR 0037](docs/adr/0037-riverpod-migration-rules.md)

A pull request may not increase the first table: the `Riverpod migration`
workflow compares it with the base branch and shows both in its summary. Run
`scripts/migration_status.sh` for live numbers.

The tables below are a snapshot, refreshed with
`scripts/migration_status.sh --write` on an up-to-date `main`. A pull request
updates only the Modules table.

<!-- metrics:begin -->
_Measured on 2026-11-30 by `scripts/migration_status.sh --write`._

| Metric | Count |
|---|---:|
| `Matrix.of` / `Matrix.read` calls | 63 |
| `getIt` uses, bridges included | 249 |
| `getIt.register*` calls | 115 |
| `Stream<Either<…>>` | 44 |
| Files importing `dartz` | 101 |
| Files in `lib/domain/app_state/` | 54 |
| UI files importing `package:matrix` | 293 |

| Progress | Count |
|---|---:|
| `getIt` uses in `*.provider.dart` bridges | 7 |
| `@riverpod` providers | 292 |
| Notifier classes | 41 |
| Consumer widgets | 137 |
| `StatefulWidget`s | 89 |
<!-- metrics:end -->

## History

One row per `--write`, so the trend stays visible.

| Date | `Matrix.of` | `getIt` uses | `getIt.register*` | `Stream<Either>` | `dartz` files | `app_state` files | UI `package:matrix` | `@riverpod` providers |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 2026-10-21 | 288 | 347 | 145 | 56 | 121 | 70 | 327 | 26 |
| 2026-11-30 | 63 | 249 | 115 | 44 | 101 | 54 | 293 | 292 |
<!-- history:end -->

## Modules

| Module | Status | Pull request |
|---|---|---|
| contacts_invitation | Controller, still on legacy interactors | #3233 |
| bootstrap, verify_device | Controllers; `twakeSupported` read from Riverpod, `showToMBootstrap` still on `MatrixState` | #3292 |
| device_settings | Fetching, renaming and removing devices on `Future` use cases + native providers + controller (the interactive auth of a removal runs in the datasource), GetIt and `app_state` removed. Device keys and verification still read the `Client` from the controller and the screen: no Patrol scenario covers them | #3389, #4139 |
| contacts | In review | #3459 |
| reactions | Use cases + native providers, GetIt removed | #3527 |
| recovery | Fetching ToM recovery words on a use case (login path covered by unit tests and a manual iOS check, no Patrol scenario with ToM); save/delete wait for their Patrol scenarios; key cache, SSSS unlock and self-verification still on interactors | #3530 |
| user_info | Contacts visibility: Controller and `Future` use cases; get user info still on its interactor. Patrol: backend-only, run manually against a mock ToM | #3532 |
| settings_app_language | Use case + native providers; `LanguageCacheManager` still in GetIt for `LocalizationService` | #3538 |
| forward | Use case + native providers + controller, GetIt removed | #3540 |
| new_group | Use cases + native providers + controller; avatar upload still on GetIt (shared) | #3541 |
| capabilities | Use case + native providers, GetIt removed | #3539 |
| preview_url | Use case + native providers, GetIt registrations removed; `MediaAPI` still reads the home `DioClient` from GetIt (shared with upload and download) | #3537 |
| settings_chat | Consumer widgets, GetIt removed; the switches read and write through `SettingsFlagController`, on `Store` directly (no repository); values still mirrored into the static `AppConfig` (#3897) | #3551, #3863 |
| spaces, folders | New code on use cases and controllers, no GetIt in its `lib` code; the chat list around it stays legacy | #3558 |
| draft_chat | Create direct chat, blocked state and unblocking from the banner (shared with the chat screen) on use cases + native providers; creating the room on a controller with a `@freezed` state, the screen only navigates or shows the snackbar; the emoji popup stays widget state; the screen reads the client from `matrixClientProvider`. `UploadManager` bridged, still read from GetIt by `SendFilesMixin`; the style classes (`ResponsiveUtils`) still on GetIt; the input text and the add-contact banner stay `ValueNotifier`s for the shared chat widgets (`ChatInputRowSendBtn`, `AddContactBanner`) | #3574, #4284 |
| new_private_chat | Opening a contact on a use case + controller (reuses the draft_chat direct chat providers); the contacts list, the search and the permission banner stay on the shared `ContactsViewControllerMixin`, which reads the `Client` from `matrixClientProvider`; `ResponsiveUtils` still on GetIt in `expansion_list.dart` | #3646 |
| search | Opening a search result on a controller (reuses the draft_chat direct chat providers, so an abandoned DM now opens a draft as in new_private_chat); the external Matrix ID lookup on the contacts profile provider; the screen reads the client from `matrixClientProvider`. Recent chats, the pre-search contacts, the contact matching (`SearchContactsAndChatsController` with `Matrix.of`) and the server message search stay on their GetIt interactors: the pre-search banner, the public groups and the message search have no Patrol scenario yet | #3722 |
| settings_profile | Own profile, accounts and saving the name or avatar on a controller + `Future` use cases, user info use case for the capability check, no `Matrix.of`, GetIt removed; the screen still reads the client from `matrixClientProvider` for the Matrix ID and the accounts picker (#3828) | #3820, #3837 |
| thread_unread | `ThreadUnreadStore` read through `threadUnreadStoreProvider` (typed as `ThreadUnreadAccess`) by the Activity, mentions, spaces, thread choices and voice message data sources, the chat screen and the unread badge; the chat list subtitle, the app icon badge, push, local notifications, read receipts and the filtered timeline still read `client.threadUnread` | #3873 |
| chat (thread timeline) | Thread screen timeline on `ThreadTimelineController`, which reads the active client from `matrixClientProvider` and opens its own room timeline through the `ThreadRoomSource` port; replies on `GetThreadRepliesUseCase`. The rest of the chat screen stays legacy | #3874 |
| room_members | Changing a role and removing a member from the member menu, removing the selected members and unbanning from Removed Users on `Future` use cases + `RoomMembersController`; transferring ownership from the member profile on a `Future` use case + `TransferOwnershipController`. The Assign roles page and the quick role picker of Exceptions stay on `SetPermissionLevelInteractor` and `BanUserInteractor`: they have no Patrol scenario yet | #3910, #3933, #3971 |
| app_grid | Loading the app grid configuration on a `Future` use case + native providers, read by the dashboard through `appGridApplicationsProvider`; interactor, `app_state` and GetIt registrations removed. The open state and the hover colours stay widget state. Patrol: the dashboard is desktop-only, so the mobile run only checks it is hidden | #4028 |
| chat_details_edit | Saving the name, topic and avatar and turning on encryption on `Future` use cases (`lib/domain/group_info`) + native providers + `ChatDetailsEditController`; support chat read from the `app.twake.support_room` account data instead of `MatrixState`; GetIt and `Matrix.of` removed. The screen still reads the `Room` from `matrixClientProvider` for display, the member pages and leaving; avatar picking stays on the shared mixins | #3980 |
| login | `authUrl` and `loginType` off `MatrixState`: each login screen passes its type to `LoginSessions.trackLogin`, the ToM set-up saves it, and `ssoLogoutUrlProvider` derives the sign-out link from the active account's saved configuration. SSO paths covered by unit tests and a manual iOS run (dex + mock ToM), no Patrol scenario; the SSO sign-out itself only runs on desktop and is not checked by hand; Drive's single sign-in not covered. The login state streams (`onClientLoginStateChanged`) wait for the account state rework (Step 4) | #3972 |
| Everything else | Legacy | |
